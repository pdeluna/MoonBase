import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/chat/data/models/game_codec.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/mentions.dart';
import 'package:moonbase_skeleton/features/media/data/firebase_storage_path.dart';
import 'package:moonbase_skeleton/features/media/data/models/media_ref_codec.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_type.dart';

/// Persistence DTO for `Message`.
///
/// Phase 3 (Slice A) adds `media` + `syncStatus`. Both have safe defaults
/// in `fromMap` so rows written by the Phase 2 schema continue to
/// deserialize:
///
/// - missing `media` field → `const []`
/// - missing `syncStatus` field → `SyncStatus.synced`
///
/// See `docs/PHASE3_DOD_ACTION_LIST.md` Section 1.2.1.
///
/// Firestore codecs ([toFirestore] / [fromFirestore]) are separate from
/// [toMap] / [fromMap]: cloud docs use `authorUid`/`text`, `createdAt` as a
/// Timestamp (write via [FieldValue.serverTimestamp]), and store media as
/// `mediaPaths: string[]` (Storage paths only — never download URLs).
/// Local-only MediaRef fields are not persisted on the cloud doc (lossy
/// round-trip by design).
/// `game` (optional): chat-game result, see `GameCodec`. Absent for plain
/// messages; old rows decode to `null`.
/// `replyToId` (optional): id of the replied-to message. Never written with
/// `game`. Outbox rows persist it via [toMap]/[fromMap].
/// `editedAt` (optional): last edit server time. Pending edits read as null
/// until the server timestamp resolves; UI shows "edited" only when non-null.
/// `location` (optional): a shared point. Absent on ordinary messages; a map
/// that cannot be read decodes as null and the text stands in.
class MessageModel {
  const MessageModel({
    required this.id,
    required this.baseId,
    required this.userId,
    required this.content,
    required this.createdAt,
    this.media = const [],
    this.syncStatus = SyncStatus.synced,
    this.game,
    this.replyToId,
    this.editedAt,
    this.location,
    this.mentionUids = const [],
  });

  factory MessageModel.fromMap(Map<String, dynamic> map) => MessageModel(
        id: map['id'] as String,
        baseId: map['baseId'] as String,
        userId: map['userId'] as String,
        content: map['content'] as String,
        createdAt: DateTime.parse(map['createdAt'] as String),
        media: MediaRefCodec.fromMapList(map['media'] as Iterable<dynamic>?),
        syncStatus: _syncStatusOr(map['syncStatus'], SyncStatus.synced),
        game: GameCodec.fromMap(map['game']),
        replyToId: map['replyToId'] as String?,
        editedAt: _parseIsoDate(map['editedAt']),
        location: _locationFrom(map['location']),
        mentionUids: _mentionUidsFrom(map['mentionUids']),
      );

  /// Firestore `bases/{baseId}/messages/{id}` → model.
  ///
  /// Pending local writes have a null `createdAt` until the server timestamp
  /// resolves. We map that to [DateTime.now] (UTC) as a **newest-end**
  /// stand-in so model time and post-map list sort stay coherent (see
  /// [ChatFirestoreDataSource.streamMessages]). The raw null is still what
  /// the pending-writes filter uses — do not use this stand-in for that.
  ///
  /// Pending `editedAt` is likewise null until ack; missing or null →
  /// [editedAt] stays null (no stand-in).
  ///
  /// `mediaPaths` → [MediaRef]s with cloud [MediaRef.storageKey]s. Lost on
  /// this path (by design): width/height/sizeBytes/mimeType/thumbnailKey/
  /// duration; [SyncStatus] is always [SyncStatus.synced]. Task 3 must teach
  /// `MediaStorage.resolveUri` to resolve `bases/...` keys — not a regression
  /// of this groundwork.
  factory MessageModel.fromFirestore(
    String id,
    String baseId,
    Map<String, dynamic> data,
  ) {
    final rawCreated = data['createdAt'];
    final createdAt = switch (rawCreated) {
      Timestamp ts => ts.toDate().toUtc(),
      DateTime dt => dt.toUtc(),
      _ => DateTime.now().toUtc(),
    };
    final rawEdited = data['editedAt'];
    final editedAt = switch (rawEdited) {
      Timestamp ts => ts.toDate().toUtc(),
      DateTime dt => dt.toUtc(),
      _ => null,
    };
    final rawReply = data['replyToId'];
    return MessageModel(
      id: id,
      baseId: baseId,
      userId: data['authorUid'] as String? ?? '',
      content: data['text'] as String? ?? '',
      createdAt: createdAt,
      media: _mediaFromFirestorePaths(data['mediaPaths'], baseId.bid),
      syncStatus: SyncStatus.synced,
      game: GameCodec.fromFirestore(data['game']),
      replyToId: rawReply is String && rawReply.isNotEmpty ? rawReply : null,
      editedAt: editedAt,
      location: _locationFrom(data['location']),
      mentionUids: _mentionUidsFrom(data['mentionUids']),
    );
  }

  static const firestoreSchemaVersion = 1;

  final String id;
  final String baseId;
  final String userId;
  final String content;
  final DateTime createdAt;
  final List<MediaRef> media;
  final SyncStatus syncStatus;

  /// Decoded by [GameCodec]; `null` for plain messages or an undecodable map.
  final ChatGame? game;

  /// Optional reply target doc id. Null when not a reply.
  final String? replyToId;

  /// Last edit time; null when never edited or edit still pending ack.
  final DateTime? editedAt;

  /// Shared point. Null when this message is not a location share.
  final ChatLocation? location;

  /// Mentioned member uids. Empty when the field was absent or unreadable.
  final List<String> mentionUids;

  Message toEntity() => Message(
        id: id.mid,
        baseId: baseId.bid,
        userId: userId.uid,
        content: content,
        createdAt: createdAt,
        media: media,
        syncStatus: syncStatus,
        game: game,
        replyToId: replyToId?.mid,
        editedAt: editedAt,
        location: location,
        mentionUids: mentionUids,
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'baseId': baseId,
        'userId': userId,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
        if (media.isNotEmpty) 'media': MediaRefCodec.toMapList(media),
        'syncStatus': syncStatus.name,
        if (game != null) 'game': GameCodec.toMap(game!),
        if (replyToId != null) 'replyToId': replyToId,
        if (editedAt != null) 'editedAt': editedAt!.toIso8601String(),
        if (location != null) 'location': _locationToMap(location!),
        if (mentionUids.isNotEmpty) 'mentionUids': mentionUids,
      };

  /// Write payload for `bases/{baseId}/messages/{id}`.
  ///
  /// Always includes `mediaPaths` (possibly `[]`) so rules can validate the
  /// list unconditionally. Only Firebase Storage paths for [baseId] are
  /// emitted — local Phase 3 keys are omitted until task 3 uploads and sets
  /// cloud [MediaRef.storageKey]s via [storagePathFor].
  ///
  /// [replyToId] is written only for non-game messages. [editedAt] is never
  /// written on create — edits use a dedicated update payload.
  Map<String, dynamic> toFirestore() => <String, dynamic>{
        'authorUid': userId,
        'text': content,
        'createdAt': FieldValue.serverTimestamp(),
        'schemaVersion': firestoreSchemaVersion,
        'mediaPaths': _cloudMediaPathsForWrite(),
        if (game != null) 'game': GameCodec.toFirestore(game!),
        if (game == null && replyToId != null) 'replyToId': replyToId,
        if (location != null)
          'location': <String, dynamic>{
            'lat': location!.lat,
            'lng': location!.lng,
            'accuracyM': location!.accuracyM,
            'capturedAt': Timestamp.fromDate(location!.capturedAt.toUtc()),
          },
        if (mentionUids.isNotEmpty) 'mentionUids': mentionUids,
      };

  /// Payload for an author edit: only `text` + server `editedAt`.
  static Map<String, dynamic> editFirestorePayload(String text) =>
      <String, dynamic>{
        'text': text,
        'editedAt': FieldValue.serverTimestamp(),
      };

  List<String> _cloudMediaPathsForWrite() {
    final bid = baseId.bid;
    return media
        .map((m) => m.storageKey)
        .where((p) => isFirebaseStoragePathForBase(p, bid))
        .toList(growable: false);
  }
}

/// True when a snapshot doc is a local **create** still waiting on the
/// server: pending writes with an unresolved `createdAt` server timestamp.
/// Edits keep a resolved `createdAt`, so they are never treated as create
/// echoes (and must stay visible in the feed).
bool isPendingCreateEcho({
  required bool hasPendingWrites,
  required Object? createdAt,
}) =>
    hasPendingWrites && createdAt == null;

/// Lossy rebuild: path → [MediaRef] with defaults for non-persisted fields.
List<MediaRef> _mediaFromFirestorePaths(Object? raw, BaseId baseId) {
  if (raw is! Iterable) return const [];
  final out = <MediaRef>[];
  for (final entry in raw) {
    if (entry is! String) continue;
    if (!isFirebaseStoragePathForBase(entry, baseId)) continue;
    final uuid = mediaUuidFromStoragePath(entry) ?? entry.split('/').last;
    final type = mediaTypeFromStoragePath(entry) ?? MediaType.image;
    out.add(
      MediaRef(
        id: MediaId(uuid),
        type: type,
        storageKey: entry,
        syncStatus: SyncStatus.synced,
      ),
    );
  }
  return List<MediaRef>.unmodifiable(out);
}

SyncStatus _syncStatusOr(Object? raw, SyncStatus fallback) {
  if (raw is! String) return fallback;
  for (final v in SyncStatus.values) {
    if (v.name == raw) return v;
  }
  return fallback;
}

Map<String, Object> _locationToMap(ChatLocation location) => <String, Object>{
      'lat': location.lat,
      'lng': location.lng,
      'accuracyM': location.accuracyM,
      'capturedAt': location.capturedAt.toUtc().toIso8601String(),
    };

ChatLocation? _locationFrom(Object? raw) {
  if (raw is! Map) return null;
  final lat = raw['lat'];
  final lng = raw['lng'];
  final accuracy = raw['accuracyM'];
  if (lat is! num || lng is! num || accuracy is! num) return null;
  final captured = switch (raw['capturedAt']) {
    Timestamp ts => ts.toDate().toUtc(),
    DateTime dt => dt.toUtc(),
    String s => DateTime.tryParse(s)?.toUtc(),
    _ => null,
  };
  if (captured == null) return null;
  return ChatLocation(
    lat: lat.toDouble(),
    lng: lng.toDouble(),
    accuracyM: accuracy.toDouble(),
    capturedAt: captured,
  );
}

List<String> _mentionUidsFrom(Object? raw) {
  if (raw is! List) return const [];
  final ids = <String>[];
  for (final item in raw) {
    if (item is! String || item.isEmpty || ids.contains(item)) continue;
    ids.add(item);
    if (ids.length == kMaxMentionUids) break;
  }
  return ids;
}

DateTime? _parseIsoDate(Object? raw) {
  if (raw is! String) return null;
  return DateTime.tryParse(raw)?.toUtc();
}
