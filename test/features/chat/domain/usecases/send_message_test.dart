import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/core/validators.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/repositories/chat_repository.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_constraints.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';
import 'package:moonbase_skeleton/features/media/domain/repositories/media_storage.dart';

class _MockChatRepo extends Mock implements ChatRepository {}

class _MockMediaStorage extends Mock implements MediaStorage {}

MediaRef _mediaRef([int i = 0]) => MediaRef(
      id: MediaId('media_$i'),
      type: MediaType.image,
      storageKey: 'b1/media_$i.jpg',
    );

MediaRef _videoRef() => const MediaRef(
      id: MediaId('video_0'),
      type: MediaType.video,
      storageKey: 'b1/video_0.mp4',
      mimeType: 'video/mp4',
    );

/// Cloud path the mock cloud storage "returns" for a staged local key.
String _cloudPathFor(String localKey) =>
    'bases/b1/media/${localKey.split('/').last}';

Message _stubMessage(String content, List<MediaRef> media) => Message(
      id: const MessageId('m1'),
      baseId: const BaseId('b1'),
      userId: const UserId('u1'),
      content: content,
      createdAt: DateTime(2026, 6, 22),
      media: media,
      syncStatus: SyncStatus.synced,
    );

void main() {
  group('SendMessage', () {
    late _MockChatRepo repo;
    late _MockMediaStorage staging;
    late _MockMediaStorage cloud;
    late SendMessage useCase;

    setUpAll(() {
      registerFallbackValue(<MediaRef>[]);
      registerFallbackValue(const BaseId('_'));
      registerFallbackValue(const UserId('_'));
      registerFallbackValue(const MessageId('_'));
      registerFallbackValue(<int>[]);
      registerFallbackValue(<String>[]);
      registerFallbackValue(
        const CoinFlipGame(source: GameSource.local, face: CoinFace.heads),
      );
      registerFallbackValue(
        ChatLocation(
          lat: 0,
          lng: 0,
          accuracyM: 0,
          capturedAt: DateTime.utc(2026),
        ),
      );
    });

    setUp(() {
      repo = _MockChatRepo();
      staging = _MockMediaStorage();
      cloud = _MockMediaStorage();
      useCase = SendMessage(
        repo,
        stagingStorage: staging,
        cloudStorage: cloud,
        // Never touch the real filesystem in unit tests.
        readStagedBytes: (uri) async => Uint8List.fromList([1, 2, 3]),
      );
    });

    /// Happy-path stubs: staging resolves to a file URI, cloud upload
    /// succeeds and returns the canonical cloud path for the key.
    void stubUploadsSucceed() {
      when(() => staging.resolveUri(any())).thenAnswer(
          (inv) async => 'file:///staged/${inv.positionalArguments[0]}');
      when(() => cloud.putBytes(
            key: any(named: 'key'),
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
          )).thenAnswer(
        (inv) async => _cloudPathFor(inv.namedArguments[#key] as String),
      );
    }

    void stubRepoSuccess(String content, List<MediaRef> media) {
      when(() => repo.sendMessage(
            baseId: any(named: 'baseId'),
            userId: any(named: 'userId'),
            content: any(named: 'content'),
            media: any(named: 'media'),
            game: any(named: 'game'),
            replyToId: any(named: 'replyToId'),
            location: any(named: 'location'),
            mentionUids: any(named: 'mentionUids'),
          )).thenAnswer((_) async => Right(_stubMessage(content, media)));
    }

    SendMessageParams params({
      String content = 'hello',
      List<MediaRef> media = const [],
      ChatGame? game,
      MessageId? replyToId,
      ChatLocation? location,
      MediaUploadControl? control,
    }) =>
        SendMessageParams(
          baseId: const BaseId('b1'),
          userId: const UserId('u1'),
          content: content,
          media: media,
          game: game,
          replyToId: replyToId,
          location: location,
          control: control,
        );

    test('forwards a shared location and rejects one outside the range',
        () async {
      final location = ChatLocation(
        lat: 35.6,
        lng: 139.7,
        accuracyM: 12,
        capturedAt: DateTime.utc(2026, 12, 20, 12),
      );
      stubRepoSuccess('📍 Near Shibuya', const []);

      final sent = await useCase(params(
        content: '📍 Near Shibuya',
        location: location,
      ));
      expect(sent, isA<Right<Failure, Message>>());
      verify(() => repo.sendMessage(
            baseId: const BaseId('b1'),
            userId: const UserId('u1'),
            content: '📍 Near Shibuya',
            media: const [],
            game: any(named: 'game'),
            location: location,
          )).called(1);

      final rejected = await useCase(params(
        content: '📍',
        location: ChatLocation(
          lat: 91,
          lng: 0,
          accuracyM: 1,
          capturedAt: DateTime.utc(2026, 12, 20, 12),
        ),
      ));
      expect(rejected, isA<Left<Failure, Message>>());
    });

    test('forwards trimmed text-only payload to the repo and returns Right',
        () async {
      stubRepoSuccess('hello', const []);

      final result = await useCase(params(content: '  hello  '));

      expect(result, isA<Right<Failure, Message>>());
      verify(() => repo.sendMessage(
            baseId: const BaseId('b1'),
            userId: const UserId('u1'),
            content: 'hello',
            media: const [],
            game: any(named: 'game'),
          )).called(1);
      // Text-only sends never touch media storage.
      verifyZeroInteractions(staging);
      verifyZeroInteractions(cloud);
    });

    test('forwards media-only payload (empty text) to the repo', () async {
      final media = [_mediaRef()];
      stubUploadsSucceed();
      stubRepoSuccess('', media);

      final result = await useCase(params(content: '   ', media: media));

      expect(result, isA<Right<Failure, Message>>());
      verify(() => repo.sendMessage(
            baseId: any(named: 'baseId'),
            userId: any(named: 'userId'),
            content: '',
            media: any(named: 'media'),
            game: any(named: 'game'),
          )).called(1);
    });

    test('rejects when both text and media are empty (no repo call)', () async {
      final result = await useCase(params(content: '   ', media: const []));

      expect(result, isA<Left<Failure, Message>>());
      final failure = (result as Left<Failure, Message>).value;
      expect(failure, isA<ValidationFailure>());
      expect(
        failure.message,
        'Write something or add a photo or video.',
      );
      verifyZeroInteractions(repo);
      verifyZeroInteractions(cloud);
    });

    test('rejects content longer than kMessageMaxLen', () async {
      final result = await useCase(
        params(content: 'x' * (kMessageMaxLen + 1)),
      );

      expect(result, isA<Left<Failure, Message>>());
      final failure = (result as Left<Failure, Message>).value;
      expect(failure, isA<ValidationFailure>());
      expect(failure.message, 'That message is too long.');
      verifyZeroInteractions(repo);
    });

    test('rejects when media.length exceeds maxMediaPerMessageDefault',
        () async {
      final media = List.generate(
        MediaConstraints.maxMediaPerMessageDefault + 1,
        _mediaRef,
      );

      final result = await useCase(params(media: media));

      expect(result, isA<Left<Failure, Message>>());
      final failure = (result as Left<Failure, Message>).value;
      expect(failure, isA<ValidationFailure>());
      expect(
        failure.message,
        'You can add up to 4 photos, or 1 video.',
      );
      verifyZeroInteractions(repo);
      // Validation runs before any upload — no orphan on a rejected payload.
      verifyZeroInteractions(cloud);
    });

    test('uploads a single video via putFile then creates the message',
        () async {
      final media = [_videoRef()];
      when(() => staging.resolveUri(any()))
          .thenAnswer((_) async => 'file:///staged/video.mp4');
      when(() => cloud.putFile(
            key: any(named: 'key'),
            filePath: any(named: 'filePath'),
            mimeType: any(named: 'mimeType'),
          )).thenAnswer(
        (inv) async => _cloudPathFor(inv.namedArguments[#key] as String),
      );
      stubRepoSuccess('', media);

      final result = await useCase(params(content: '', media: media));

      expect(result, isA<Right<Failure, Message>>());
      final putFilePath = verify(() => cloud.putFile(
            key: 'b1/video_0.mp4',
            filePath: captureAny(named: 'filePath'),
            mimeType: 'video/mp4',
          )).captured.single as String;
      expect(putFilePath, contains('staged'));
      expect(putFilePath, contains('video.mp4'));
      verifyNever(() => cloud.putBytes(
            key: any(named: 'key'),
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
          ));
      final sent = verify(() => repo.sendMessage(
            baseId: any(named: 'baseId'),
            userId: any(named: 'userId'),
            content: '',
            media: captureAny(named: 'media'),
            game: any(named: 'game'),
          )).captured.single as List<MediaRef>;
      expect(sent.single.storageKey, 'bases/b1/media/video_0.mp4');
    });

    test('rejects a video mixed with a photo', () async {
      final result = await useCase(params(media: [_mediaRef(), _videoRef()]));

      expect(result, isA<Left<Failure, Message>>());
      final failure = (result as Left<Failure, Message>).value;
      expect(failure, isA<ValidationFailure>());
      expect(failure.message, 'A video has to be sent on its own.');
      verifyZeroInteractions(staging);
      verifyZeroInteractions(cloud);
      verifyZeroInteractions(repo);
    });

    test('rejects two videos', () async {
      final result = await useCase(params(media: [_videoRef(), _videoRef()]));

      expect(result, isA<Left<Failure, Message>>());
      final failure = (result as Left<Failure, Message>).value;
      expect(failure.message, 'A video has to be sent on its own.');
      verifyZeroInteractions(cloud);
      verifyZeroInteractions(repo);
    });

    test(
        'uploads every attachment then creates the message once with '
        'cloud storage keys (upload-then-create)', () async {
      final media = [_mediaRef(0), _mediaRef(1)];
      stubUploadsSucceed();
      stubRepoSuccess('hi', media);

      final result = await useCase(params(content: 'hi', media: media));

      expect(result, isA<Right<Failure, Message>>());

      // Each staged attachment was uploaded exactly once, in order. (That
      // the create only happens after uploads is proven by the
      // all-or-nothing test below: a failed upload → repo never called.)
      verifyInOrder([
        () => cloud.putBytes(
              key: 'b1/media_0.jpg',
              bytes: any(named: 'bytes'),
              mimeType: any(named: 'mimeType'),
            ),
        () => cloud.putBytes(
              key: 'b1/media_1.jpg',
              bytes: any(named: 'bytes'),
              mimeType: any(named: 'mimeType'),
            ),
      ]);

      // The message doc gets the rewritten cloud paths, not the local keys.
      final sent = verify(() => repo.sendMessage(
            baseId: const BaseId('b1'),
            userId: const UserId('u1'),
            content: 'hi',
            media: captureAny(named: 'media'),
            game: any(named: 'game'),
          )).captured.single as List<MediaRef>;
      expect(
        sent.map((m) => m.storageKey).toList(),
        ['bases/b1/media/media_0.jpg', 'bases/b1/media/media_1.jpg'],
      );
    });

    test('three photos combine progress as (finished + current) / 3', () async {
      final media = [_mediaRef(0), _mediaRef(1), _mediaRef(2)];
      when(() => staging.resolveUri(any())).thenAnswer(
          (inv) async => 'file:///staged/${inv.positionalArguments[0]}');
      when(() => cloud.putBytes(
            key: any(named: 'key'),
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
            control: any(named: 'control'),
          )).thenAnswer((inv) async {
        final item = inv.namedArguments[#control] as MediaUploadControl?;
        item?.report(0.5, MediaUploadPhase.uploading);
        return _cloudPathFor(inv.namedArguments[#key] as String);
      });
      stubRepoSuccess('hi', media);

      final seen = <double>[];
      final control = MediaUploadControl(
        onProgress: (p) => seen.add(p.fraction),
      );
      final result = await useCase(
        params(content: 'hi', media: media, control: control),
      );

      expect(result, isA<Right<Failure, Message>>());
      expect(seen, [
        0.5 / 3,
        1 / 3,
        (1 + 0.5) / 3,
        2 / 3,
        (2 + 0.5) / 3,
        1.0,
        1.0,
      ]);
    });

    test(
        'all-or-nothing: a failed upload aborts the send — no message doc, '
        'failure surfaced as Left', () async {
      final media = [_mediaRef(0), _mediaRef(1)];
      when(() => staging.resolveUri(any()))
          .thenAnswer((inv) async => 'file:///staged/x');
      // First upload succeeds; second throws a typed Failure (as the pass-1
      // FirebaseMediaStorage does).
      when(() => cloud.putBytes(
            key: 'b1/media_0.jpg',
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
          )).thenAnswer((_) async => _cloudPathFor('b1/media_0.jpg'));
      when(() => cloud.putBytes(
            key: 'b1/media_1.jpg',
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
          )).thenThrow(const NetworkFailure('upload failed'));

      final result = await useCase(params(content: 'hi', media: media));

      expect(result, isA<Left<Failure, Message>>());
      final failure = (result as Left<Failure, Message>).value;
      expect(failure, isA<NetworkFailure>());
      expect(failure.message, 'upload failed');
      // The partial success (media_0, now an orphan in Storage) must NOT
      // produce a message doc.
      verifyNever(() => repo.sendMessage(
            baseId: any(named: 'baseId'),
            userId: any(named: 'userId'),
            content: any(named: 'content'),
            media: any(named: 'media'),
          ));
    });

    test(
        'retry after partial upload starts clean: same local keys re-uploaded, '
        'exactly one message with only fresh cloud paths', () async {
      // Same MediaRef instances the UI would retain across failure → retry
      // (ChatScreen keeps _stagedMedia; use case must not mutate them).
      final media = [_mediaRef(0), _mediaRef(1)];
      when(() => staging.resolveUri(any())).thenAnswer(
          (inv) async => 'file:///staged/${inv.positionalArguments[0]}');

      var media1Attempts = 0;
      when(() => cloud.putBytes(
            key: 'b1/media_0.jpg',
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
          )).thenAnswer((_) async => _cloudPathFor('b1/media_0.jpg'));
      when(() => cloud.putBytes(
            key: 'b1/media_1.jpg',
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
          )).thenAnswer((_) async {
        media1Attempts++;
        if (media1Attempts == 1) {
          throw const NetworkFailure('upload failed');
        }
        return _cloudPathFor('b1/media_1.jpg');
      });

      final first = await useCase(params(content: 'hi', media: media));
      expect(first, isA<Left<Failure, Message>>());
      verifyNever(() => repo.sendMessage(
            baseId: any(named: 'baseId'),
            userId: any(named: 'userId'),
            content: any(named: 'content'),
            media: any(named: 'media'),
          ));

      // Staged refs must still hold local keys — not cloud paths from the
      // aborted attempt — so retry is a full re-upload, not a resume.
      expect(media.map((m) => m.storageKey).toList(), [
        'b1/media_0.jpg',
        'b1/media_1.jpg',
      ]);

      stubRepoSuccess('hi', media);
      final second = await useCase(params(content: 'hi', media: media));
      expect(second, isA<Right<Failure, Message>>());

      // putBytes was always called with local keys (never cloud paths).
      final putKeys = verify(() => cloud.putBytes(
            key: captureAny(named: 'key'),
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
          )).captured.cast<String>();
      expect(putKeys, [
        'b1/media_0.jpg', // attempt 1
        'b1/media_1.jpg', // attempt 1 (fails)
        'b1/media_0.jpg', // retry
        'b1/media_1.jpg', // retry
      ]);
      expect(putKeys, everyElement(isNot(startsWith('bases/'))));

      // Exactly one message create; mediaPaths are only fresh cloud paths.
      final sent = verify(() => repo.sendMessage(
            baseId: const BaseId('b1'),
            userId: const UserId('u1'),
            content: 'hi',
            media: captureAny(named: 'media'),
            game: any(named: 'game'),
          )).captured.single as List<MediaRef>;
      expect(
        sent.map((m) => m.storageKey).toList(),
        ['bases/b1/media/media_0.jpg', 'bases/b1/media/media_1.jpg'],
      );
    });

    test('raw (non-Failure) upload throw is guarded into Left, never thrown',
        () async {
      final media = [_mediaRef()];
      when(() => staging.resolveUri(any()))
          .thenAnswer((_) async => 'file:///staged/x');
      when(() => cloud.putBytes(
            key: any(named: 'key'),
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
          )).thenThrow(Exception('plugin blew up'));

      final result = await useCase(params(media: media));

      expect(result, isA<Left<Failure, Message>>());
      verifyNever(() => repo.sendMessage(
            baseId: any(named: 'baseId'),
            userId: any(named: 'userId'),
            content: any(named: 'content'),
            media: any(named: 'media'),
          ));
    });

    test('staging resolve failure aborts before any upload', () async {
      final media = [_mediaRef()];
      when(() => staging.resolveUri(any()))
          .thenThrow(const CacheFailure('staged file missing'));

      final result = await useCase(params(media: media));

      expect(result, isA<Left<Failure, Message>>());
      final failure = (result as Left<Failure, Message>).value;
      expect(failure, isA<CacheFailure>());
      verifyZeroInteractions(cloud);
      verifyZeroInteractions(repo);
    });

    test('forwards full payload (text + media at the cap) on success',
        () async {
      final media = List.generate(
        MediaConstraints.maxMediaPerMessageDefault,
        _mediaRef,
      );
      stubUploadsSucceed();
      stubRepoSuccess('hi', media);

      final result = await useCase(params(content: 'hi', media: media));

      expect(result, isA<Right<Failure, Message>>());
      final sent = verify(() => repo.sendMessage(
            baseId: const BaseId('b1'),
            userId: const UserId('u1'),
            content: 'hi',
            media: captureAny(named: 'media'),
            game: any(named: 'game'),
          )).captured.single as List<MediaRef>;
      expect(sent, hasLength(MediaConstraints.maxMediaPerMessageDefault));
      expect(
        sent.map((m) => m.storageKey),
        everyElement(startsWith('bases/b1/media/')),
      );
    });

    test('forwards a local game with no media', () async {
      const game = DiceRollGame(
        source: GameSource.local,
        sides: 6,
        rolls: [3, 5],
      );
      stubRepoSuccess('🎲 Rolled 2d6: 3 + 5 = 8 (offline)', const []);

      final result = await useCase(params(
        content: '🎲 Rolled 2d6: 3 + 5 = 8 (offline)',
        game: game,
      ));

      expect(result, isA<Right<Failure, Message>>());
      verify(() => repo.sendMessage(
            baseId: const BaseId('b1'),
            userId: const UserId('u1'),
            content: '🎲 Rolled 2d6: 3 + 5 = 8 (offline)',
            media: const [],
            game: game,
          )).called(1);
      verifyZeroInteractions(cloud);
    });

    test('rejects a server-sourced game without calling the repo', () async {
      const game = CoinFlipGame(
        source: GameSource.server,
        face: CoinFace.heads,
      );

      final result = await useCase(params(content: 'Heads', game: game));

      expect(result, isA<Left<Failure, Message>>());
      final failure = (result as Left<Failure, Message>).value;
      expect(failure, isA<ValidationFailure>());
      expect(failure.message, 'Online games are played by the server.');
      verifyZeroInteractions(repo);
    });

    test('rejects a local game with media without uploading or sending',
        () async {
      const game = CoinFlipGame(
        source: GameSource.local,
        face: CoinFace.heads,
      );

      final result = await useCase(params(
        content: 'Heads',
        media: [_mediaRef()],
        game: game,
      ));

      expect(result, isA<Left<Failure, Message>>());
      final failure = (result as Left<Failure, Message>).value;
      expect(failure, isA<ValidationFailure>());
      expect(failure.message, "A game can't include photos.");
      verifyZeroInteractions(staging);
      verifyZeroInteractions(cloud);
      verifyZeroInteractions(repo);
    });

    test('forwards replyToId to the repo', () async {
      stubRepoSuccess('re', const []);

      final result = await useCase(params(
        content: 're',
        replyToId: const MessageId('orig-1'),
      ));

      expect(result, isA<Right<Failure, Message>>());
      verify(() => repo.sendMessage(
            baseId: const BaseId('b1'),
            userId: const UserId('u1'),
            content: 're',
            media: const [],
            game: any(named: 'game'),
            replyToId: const MessageId('orig-1'),
          )).called(1);
    });

    test('rejects a local game with replyToId', () async {
      const game = CoinFlipGame(
        source: GameSource.local,
        face: CoinFace.heads,
      );

      final result = await useCase(params(
        content: 'Heads',
        game: game,
        replyToId: const MessageId('orig-1'),
      ));

      expect(result, isA<Left<Failure, Message>>());
      final failure = (result as Left<Failure, Message>).value;
      expect(failure, isA<ValidationFailure>());
      expect(failure.message, "A game can't be a reply.");
      verifyZeroInteractions(repo);
    });

    test('cancel on the second of three photos creates no message', () async {
      final media = [_mediaRef(0), _mediaRef(1), _mediaRef(2)];
      when(() => staging.resolveUri(any())).thenAnswer(
          (inv) async => 'file:///staged/${inv.positionalArguments[0]}');
      final control = MediaUploadControl();
      when(() => cloud.putBytes(
            key: any(named: 'key'),
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
            control: any(named: 'control'),
          )).thenAnswer((inv) async {
        final key = inv.namedArguments[#key] as String;
        if (key == 'b1/media_1.jpg') {
          control.cancel();
          throw const NetworkFailure('upload failed');
        }
        return _cloudPathFor(key);
      });

      final result = await useCase(
        params(content: 'hi', media: media, control: control),
      );

      expect(result, isA<Left<Failure, Message>>());
      expect(
        (result as Left<Failure, Message>).value,
        isA<UploadCancelledFailure>(),
      );
      verifyNever(() => repo.sendMessage(
            baseId: any(named: 'baseId'),
            userId: any(named: 'userId'),
            content: any(named: 'content'),
            media: any(named: 'media'),
          ));
    });

    test('cancel just before create creates no message', () async {
      final media = [_mediaRef(0)];
      when(() => staging.resolveUri(any())).thenAnswer(
          (inv) async => 'file:///staged/${inv.positionalArguments[0]}');
      final control = MediaUploadControl();
      when(() => cloud.putBytes(
            key: any(named: 'key'),
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
            control: any(named: 'control'),
          )).thenAnswer((inv) async {
        control.cancel();
        return _cloudPathFor(inv.namedArguments[#key] as String);
      });

      final result = await useCase(
        params(content: 'hi', media: media, control: control),
      );

      expect(
        (result as Left<Failure, Message>).value,
        isA<UploadCancelledFailure>(),
      );
      verifyNever(() => repo.sendMessage(
            baseId: any(named: 'baseId'),
            userId: any(named: 'userId'),
            content: any(named: 'content'),
            media: any(named: 'media'),
          ));
    });

    test('cancel plus a simultaneous upload failure returns cancelled',
        () async {
      final media = [_mediaRef(0)];
      when(() => staging.resolveUri(any())).thenAnswer(
          (inv) async => 'file:///staged/${inv.positionalArguments[0]}');
      final control = MediaUploadControl();
      when(() => cloud.putBytes(
            key: any(named: 'key'),
            bytes: any(named: 'bytes'),
            mimeType: any(named: 'mimeType'),
            control: any(named: 'control'),
          )).thenAnswer((inv) async {
        control.cancel();
        throw const NetworkFailure('upload failed');
      });

      final result = await useCase(
        params(content: 'hi', media: media, control: control),
      );

      expect(
        (result as Left<Failure, Message>).value,
        isA<UploadCancelledFailure>(),
      );
      verifyNever(() => repo.sendMessage(
            baseId: any(named: 'baseId'),
            userId: any(named: 'userId'),
            content: any(named: 'content'),
            media: any(named: 'media'),
          ));
    });
  });
}
