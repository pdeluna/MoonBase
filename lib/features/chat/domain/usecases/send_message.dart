import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/core/validators.dart';
import 'package:moonbase_skeleton/features/chat/domain/chat_media_policy.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/mentions.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_constraints.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';

/// Reads the bytes of a staged attachment given the URI resolved by the
/// staging [MediaStorage]. Injectable so tests never touch the filesystem;
/// the default reads a `file://` URI via `dart:io`.
///
/// **iOS unverified:** default `File.fromUri` path is proven on Android only;
/// iOS staging/file-path behavior differs — verify on iOS build day (see
/// FIRESTORE_SCHEMA.md Task 3 notes alongside HEIC).
typedef StagedBytesReader = Future<Uint8List> Function(String uri);

Future<Uint8List> _readFileUriBytes(String uri) =>
    File.fromUri(Uri.parse(uri)).readAsBytes();

class SendMessageParams {
  const SendMessageParams({
    required this.baseId,
    required this.userId,
    required this.content,
    this.media = const [],
    this.messageId,
    this.game,
    this.replyToId,
    this.location,
    this.mentionUids = const [],
    this.control,
  });

  final BaseId baseId;
  final UserId userId;
  final String content;

  /// Optional client-chosen document id (pending-send outbox). Forwarded to
  /// `ChatRepository.sendMessage` unchanged; null lets the data source mint.
  final MessageId? messageId;

  /// Zero or more media attachments. Capped per message by
  /// `MediaConstraints.maxMediaPerMessageDefault` (default 4 photos) or
  /// exactly one video alone. The use case also rejects the call when this is
  /// empty AND [content] is blank.
  final List<MediaRef> media;

  /// Offline chat-game result. Must be `GameSource.local`; [content] carries
  /// `gameFallbackText(game)`. Null for plain messages.
  final ChatGame? game;

  /// Optional id of the message being replied to. Must not be set together
  /// with [game]. Persisted through the outbox via `Message.replyToId`.
  final MessageId? replyToId;

  /// Point to store on the message. Null for an ordinary send.
  final ChatLocation? location;

  /// Mentioned member uids, already filtered to tokens still in the text.
  /// Empty omits the field.
  final List<String> mentionUids;

  /// Optional upload progress and cancel. Null keeps a silent send.
  final MediaUploadControl? control;
}

/// Validates a chat-message payload then forwards to the repository.
///
/// Phase 3 (Slice A) validation rules — kept in this single file so the UI
/// and the use case cannot disagree about what "a valid message" is:
///
/// 1. **Text-or-media rule.** At least one of (non-empty trimmed text) or
///    (non-empty media list) must be present. Both empty → `Left(ValidationFailure)`.
/// 2. **Text length cap.** Trimmed text length must not exceed
///    `kMessageMaxLen`.
/// 3. **Media count / shape.** Up to 4 photos, or exactly one video alone
///    (no mix). Mirrors Firestore `mediaPaths` rules.
/// 4. **Media type policy.** Every attachment must be allowed by
///    [ChatMediaPolicy].
/// 5. **Game rule.** A `game` must be `GameSource.local` and carry no media.
/// 6. **Reply rule.** [SendMessageParams.replyToId] must not be set together
///    with [SendMessageParams.game].
///
/// Validation failures return `Left(Failure)` with a user-facing message.
/// There is intentionally no `try`/`catch` here — repository
/// failures already come back as `Left(Failure)` via `guard(...)`, and every
/// staging-read / cloud-upload step below runs inside `guard(...)` too.
///
/// ## Week 5 task 3 pass 2 — upload-then-create
///
/// When [SendMessageParams.media] is non-empty, each staged attachment is
/// uploaded via [cloudStorage] (images: bytes + JPEG compress; video: file
/// path + transcode + `putFile`). The message doc is created **once, after
/// all uploads resolve**, with the returned cloud paths as the attachments'
/// storage keys — never create-then-patch (Firestore rules deny message
/// updates).
///
/// **All-or-nothing:** if any upload fails, no message is created and the
/// first failure is returned as `Left`. Attachments uploaded before the
/// failure remain **orphaned** in Storage — accepted MVP tradeoff, logged
/// below; client cleanup is impossible (Storage ADR denies client deletes)
/// and deferred to the Admin-cleanup trigger row.
///
/// **Guard obligation honored:** cloud put APIs throw typed failures; every
/// staging-read + upload runs inside `guard(...)`, so failures surface as
/// `Left(Failure)`, never a raw throw.
class SendMessage implements UseCase<Message, SendMessageParams> {
  SendMessage(
    this.repo, {
    required this.stagingStorage,
    required this.cloudStorage,
    StagedBytesReader? readStagedBytes,
  }) : _readStagedBytes = readStagedBytes ?? _readFileUriBytes;

  final ChatRepository repo;

  /// Where the picker persisted the staged bytes (local files).
  final MediaStorage stagingStorage;

  /// Cloud upload target (compress + upload; throws typed `Failure`s).
  final MediaStorage cloudStorage;

  final StagedBytesReader _readStagedBytes;

  @override
  Future<Either<Failure, Message>> call(SendMessageParams p) async {
    final content = p.content.trim();
    final media = p.media;

    if (!isValidMessageInput(text: content, mediaCount: media.length)) {
      if (content.length > kMessageMaxLen) {
        return const Left(ValidationFailure('That message is too long.'));
      }
      return const Left(ValidationFailure(
        'Write something or add a photo or video.',
      ));
    }

    if (media.any((m) => !ChatMediaPolicy.allows(m.type))) {
      return const Left(MediaUnsupportedFailure(
        "That file type isn't supported.",
      ));
    }

    final videoCount = media.where((m) => m.type == MediaType.video).length;
    final imageCount = media.where((m) => m.type == MediaType.image).length;
    if (videoCount > 0 && (imageCount > 0 || videoCount > 1)) {
      return const Left(ValidationFailure(
        'A video has to be sent on its own.',
      ));
    }
    if (imageCount > MediaConstraints.maxMediaPerMessageDefault) {
      return const Left(ValidationFailure(
        'You can add up to 4 photos, or 1 video.',
      ));
    }

    if (p.mentionUids.length > kMaxMentionUids ||
        p.mentionUids.any((uid) => uid.isEmpty)) {
      return const Left(ValidationFailure('Those mentions are not valid.'));
    }

    final location = p.location;
    if (location != null &&
        (location.lat < -90 ||
            location.lat > 90 ||
            location.lng < -180 ||
            location.lng > 180 ||
            location.accuracyM < 0)) {
      return const Left(ValidationFailure('That location is not valid.'));
    }

    final game = p.game;
    if (game != null) {
      if (game.source != GameSource.local) {
        return const Left(ValidationFailure(
          'Online games are played by the server.',
        ));
      }
      if (media.isNotEmpty) {
        return const Left(ValidationFailure("A game can't include photos."));
      }
      if (p.replyToId != null) {
        return const Left(ValidationFailure(
          "A game can't be a reply.",
        ));
      }
    }

    var mediaToSend = media;
    if (media.isNotEmpty) {
      final uploadResult = await _uploadAll(media, p.control);
      if (p.control?.isCancelled ?? false) {
        return const Left(UploadCancelledFailure());
      }
      final failure = uploadResult.match<Failure?>((f) => f, (uploaded) {
        mediaToSend = uploaded;
        return null;
      });
      if (failure != null) return Left(failure);
    }

    p.control?.markCreateStarted();
    return repo.sendMessage(
      baseId: p.baseId,
      userId: p.userId,
      content: content,
      media: mediaToSend,
      messageId: p.messageId,
      game: p.game,
      replyToId: p.replyToId,
      location: p.location,
      mentionUids: p.mentionUids.isEmpty ? null : p.mentionUids,
    );
  }

  /// Uploads every staged attachment sequentially; aborts on the first
  /// failure (all-or-nothing). On success returns the attachments with
  /// [MediaRef.storageKey] rewritten to the canonical cloud path returned
  /// by [MediaStorage.putBytes] / [MediaStorage.putFile].
  Future<Either<Failure, List<MediaRef>>> _uploadAll(
    List<MediaRef> media,
    MediaUploadControl? control,
  ) async {
    final uploaded = <MediaRef>[];
    for (final m in media) {
      if (control?.isCancelled ?? false) {
        return const Left(UploadCancelledFailure());
      }
      final finished = uploaded.length;
      final itemControl = control == null
          ? null
          : MediaUploadControl(
              parent: control,
              mapFraction: (f) => (finished + f) / media.length,
            );
      final result = await guard(() async {
        final uri = await stagingStorage.resolveUri(m.storageKey);
        if (m.type == MediaType.video) {
          final filePath = Uri.parse(uri).toFilePath();
          final cloudPath = await cloudStorage.putFile(
            key: m.storageKey,
            filePath: filePath,
            mimeType: m.mimeType ?? 'video/mp4',
            control: itemControl,
          );
          itemControl?.report(1, MediaUploadPhase.uploading);
          return m.copyWith(storageKey: cloudPath);
        }
        final bytes = await _readStagedBytes(uri);
        final cloudPath = await cloudStorage.putBytes(
          key: m.storageKey,
          bytes: bytes,
          mimeType: m.mimeType ?? 'image/jpeg',
          control: itemControl,
        );
        itemControl?.report(1, MediaUploadPhase.uploading);
        return m.copyWith(storageKey: cloudPath);
      });

      final failure = result.match<Failure?>((f) => f, (ref) {
        uploaded.add(ref);
        return null;
      });
      if (failure != null) {
        // Accepted MVP tradeoff: already-uploaded objects are now orphans in
        // Storage. Client delete is denied by the Storage ADR — do not
        // attempt cleanup here; deferred to Admin-side cleanup.
        developer.log(
          'Send aborted after ${uploaded.length}/${media.length} uploads '
          '(${failure.message}). Orphaned objects: '
          '${uploaded.map((u) => u.storageKey).join(', ')}',
          name: 'SendMessage',
        );
        return Left(failure);
      }
    }
    return Right(List.unmodifiable(uploaded));
  }
}
