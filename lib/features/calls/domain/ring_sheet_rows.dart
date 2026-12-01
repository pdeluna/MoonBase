import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';

/// Per-person cap. The server refuses a fourth ring; the row shows it.
const int ringLimit = 3;

/// A base member the sheet may list. [nickname] is the name it sorts by.
@immutable
class RingSheetMember {
  const RingSheetMember({required this.userId, required this.nickname});

  final UserId userId;
  final String nickname;

  @override
  bool operator ==(Object other) {
    return other is RingSheetMember &&
        other.userId == userId &&
        other.nickname == nickname;
  }

  @override
  int get hashCode => Object.hash(userId, nickname);
}

/// What the trailing button on a row does.
enum RingRowAction { ring, cancel }

/// One person not currently in the call.
@immutable
class RingSheetRow {
  const RingSheetRow({
    required this.userId,
    required this.nickname,
    required this.status,
    required this.action,
    required this.enabled,
  });

  final UserId userId;
  final String nickname;

  /// Phase label. Null when this person has no ring doc.
  final String? status;
  final RingRowAction action;
  final bool enabled;

  @override
  bool operator ==(Object other) {
    return other is RingSheetRow &&
        other.userId == userId &&
        other.nickname == nickname &&
        other.status == status &&
        other.action == action &&
        other.enabled == enabled;
  }

  @override
  int get hashCode => Object.hash(userId, nickname, status, action, enabled);
}

/// Members other than [signedInUserId] who are not in [participantIds],
/// sorted by nickname.
///
/// A ring is still ringing only while `expiresAt` is strictly after [now].
/// At that moment, or after it, `status` stays `ringing` and the row is
/// not answered. An active ring wins over the three-ring cap, so a third
/// ring that has not expired yet still offers Cancel.
List<RingSheetRow> ringSheetRows({
  required List<RingSheetMember> members,
  required Set<UserId> participantIds,
  required UserId? signedInUserId,
  required List<MemberRing> rings,
  required DateTime now,
}) {
  final byUser = <UserId, MemberRing>{
    for (final ring in rings) ring.userId: ring,
  };
  final listed = <RingSheetMember>[];
  final seen = <UserId>{};
  for (final member in members) {
    if (member.userId == signedInUserId) continue;
    if (participantIds.contains(member.userId)) continue;
    if (!seen.add(member.userId)) continue;
    listed.add(member);
  }
  listed.sort((a, b) {
    final byName = a.nickname.toLowerCase().compareTo(b.nickname.toLowerCase());
    if (byName != 0) return byName;
    return a.userId.value.compareTo(b.userId.value);
  });
  return [
    for (final member in listed) _row(member, byUser[member.userId], now),
  ];
}

RingSheetRow _row(RingSheetMember member, MemberRing? ring, DateTime now) {
  if (ring != null &&
      ring.status == RingStatus.ringing &&
      ring.expiresAt.isAfter(now)) {
    return RingSheetRow(
      userId: member.userId,
      nickname: member.nickname,
      status: 'Ringing',
      action: RingRowAction.cancel,
      enabled: true,
    );
  }
  if (ring != null && ring.ringCount >= ringLimit) {
    return RingSheetRow(
      userId: member.userId,
      nickname: member.nickname,
      status: 'Rung 3 times',
      action: RingRowAction.ring,
      enabled: false,
    );
  }
  return RingSheetRow(
    userId: member.userId,
    nickname: member.nickname,
    status: _phase(ring),
    action: RingRowAction.ring,
    enabled: true,
  );
}

String? _phase(MemberRing? ring) {
  switch (ring?.status) {
    case null:
      return null;
    case RingStatus.ringing:
      return 'No answer';
    case RingStatus.accepted:
      return 'Answered';
    case RingStatus.cancelled:
      return 'Cancelled';
  }
}
