import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';

/// Per-person cap. The server refuses a fourth ring; the row shows it.
const int ringLimit = 3;

/// How long a missed or cancelled ring keeps its label after `expiresAt`.
const Duration ringSheetRecent = Duration(minutes: 2);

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
/// At that moment the row is "No answer" until [ringSheetRecent] later, and
/// a cancelled ring keeps "Cancelled" for the same stretch. `accepted` is
/// history and has no label. An active ring wins over the three-ring cap,
/// so a third ring that has not expired yet still offers Cancel. The cap
/// still reads "Rung 3 times" after the label window.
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
    status: _phase(ring, now),
    action: RingRowAction.ring,
    enabled: true,
  );
}

String? _phase(MemberRing? ring, DateTime now) {
  if (ring == null) return null;
  final recent = now.isBefore(ring.expiresAt.add(ringSheetRecent));
  switch (ring.status) {
    case RingStatus.ringing:
      return recent ? 'No answer' : null;
    case RingStatus.accepted:
      return null;
    case RingStatus.cancelled:
      return recent ? 'Cancelled' : null;
  }
}
