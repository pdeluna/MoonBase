import 'package:flutter/foundation.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/media/domain/entities/media_ref.dart';

/// A point shared in chat. [capturedAt] is when the phone took the fix, in UTC.
@immutable
class ChatLocation {
  const ChatLocation({
    required this.lat,
    required this.lng,
    required this.accuracyM,
    required this.capturedAt,
  });

  final double lat;
  final double lng;

  /// Radius of uncertainty in metres.
  final double accuracyM;

  final DateTime capturedAt;

  @override
  bool operator ==(Object other) =>
      other is ChatLocation &&
      other.lat == lat &&
      other.lng == lng &&
      other.accuracyM == accuracyM &&
      other.capturedAt == capturedAt;

  @override
  int get hashCode => Object.hash(lat, lng, accuracyM, capturedAt);
}

/// A single chat message belonging to a base.
///
/// Phase 3 (Slice A) adds two fields to the Phase 2 shape:
///
/// - [media]: zero or more `MediaRef`s attached to the message. Capped per
///   message by `MediaConstraints.maxMediaPerMessageDefault` (default 4) —
///   the cap is enforced in `SendMessage`, not on the entity itself.
/// - [syncStatus]: Phase 4 outbox-sync support. Always
///   [SyncStatus.synced] while the app is local-only; future Phase 4 writes
///   start as [SyncStatus.localOnly] and the sync service replays them.
///
/// See `docs/PHASE3_DOD_ACTION_LIST.md` Section 1.1.1.
class Message {
  const Message({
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

  final MessageId id;
  final BaseId baseId;
  final UserId userId;
  final String content;
  final DateTime createdAt;
  final List<MediaRef> media;
  final SyncStatus syncStatus;

  /// Set when this message is a chat-game result. Rendered from this value,
  /// never from [content]. Null for ordinary messages.
  final ChatGame? game;

  /// Doc id of the message this one replies to. Null when not a reply.
  /// Never set together with [game].
  final MessageId? replyToId;

  /// Server time of the last edit. Null until an edit is acknowledged (a
  /// pending `editedAt` server timestamp reads as null). UI shows "edited"
  /// only when this is non-null.
  final DateTime? editedAt;

  /// Point shared with this message. Null for an ordinary message. The text
  /// is the fallback older clients show.
  final ChatLocation? location;

  /// Members @-mentioned in [content], in the order they were picked. Empty
  /// when nobody was mentioned. A later rename does not update this list.
  final List<String> mentionUids;

  /// True while this message exists only on this device (outbox entry that
  /// has not been acknowledged by the backend): `localOnly`, `uploading`,
  /// or `failed`.
  bool get isPending => syncStatus != SyncStatus.synced;

  Message copyWith({
    MessageId? id,
    BaseId? baseId,
    UserId? userId,
    String? content,
    DateTime? createdAt,
    List<MediaRef>? media,
    SyncStatus? syncStatus,
    ChatGame? game,
    MessageId? replyToId,
    DateTime? editedAt,
    ChatLocation? location,
    List<String>? mentionUids,
  }) {
    return Message(
      id: id ?? this.id,
      baseId: baseId ?? this.baseId,
      userId: userId ?? this.userId,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      media: media ?? this.media,
      syncStatus: syncStatus ?? this.syncStatus,
      game: game ?? this.game,
      replyToId: replyToId ?? this.replyToId,
      editedAt: editedAt ?? this.editedAt,
      location: location ?? this.location,
      mentionUids: mentionUids ?? this.mentionUids,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Message &&
        other.id == id &&
        other.baseId == baseId &&
        other.userId == userId &&
        other.content == content &&
        other.createdAt == createdAt &&
        _listEquals(other.media, media) &&
        other.syncStatus == syncStatus &&
        other.game == game &&
        other.replyToId == replyToId &&
        other.editedAt == editedAt &&
        other.location == location &&
        _listEquals(other.mentionUids, mentionUids);
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      baseId,
      userId,
      content,
      createdAt,
      Object.hashAll(media),
      syncStatus,
      game,
      replyToId,
      editedAt,
      location,
      Object.hashAll(mentionUids),
    );
  }

  @override
  String toString() {
    return 'Message(id: $id, baseId: $baseId, userId: $userId, content: $content, '
        'createdAt: $createdAt, media: ${media.length} item(s), syncStatus: $syncStatus, '
        'game: $game, replyToId: $replyToId, editedAt: $editedAt, '
        'location: $location)';
  }
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
