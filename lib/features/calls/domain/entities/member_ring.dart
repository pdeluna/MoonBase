import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';

/// `status` on `bases/{baseId}/calls/{callId}/rings/{targetUid}`.
enum RingStatus { ringing, accepted, cancelled }

/// One person's ring doc, as a client is allowed to read it.
@immutable
class MemberRing {
  const MemberRing({
    required this.userId,
    required this.status,
    required this.ringCount,
    required this.expiresAt,
  });

  final UserId userId;
  final RingStatus status;

  /// How many times this doc was set to ringing. The server stops at 3.
  final int ringCount;

  /// When this ring stops counting as still ringing. The status stays
  /// `ringing` after this moment; a reader treats it as not answered.
  final DateTime expiresAt;

  @override
  bool operator ==(Object other) {
    return other is MemberRing &&
        other.userId == userId &&
        other.status == status &&
        other.ringCount == ringCount &&
        other.expiresAt == expiresAt;
  }

  @override
  int get hashCode => Object.hash(userId, status, ringCount, expiresAt);

  @override
  String toString() =>
      'MemberRing(${userId.value}, ${status.name}, $ringCount)';
}
