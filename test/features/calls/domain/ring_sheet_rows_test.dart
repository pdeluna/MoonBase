import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_sheet_rows.dart';

void main() {
  final now = DateTime.utc(2026, 6, 1, 12);
  const cara = RingSheetMember(userId: UserId('cara'), nickname: 'Cara');
  const grace = RingSheetMember(userId: UserId('grace'), nickname: 'Grace');
  const ada = RingSheetMember(userId: UserId('ada'), nickname: 'Ada');

  MemberRing ring({
    String userId = 'cara',
    RingStatus status = RingStatus.ringing,
    int ringCount = 1,
    DateTime? expiresAt,
  }) {
    return MemberRing(
      userId: UserId(userId),
      status: status,
      ringCount: ringCount,
      expiresAt: expiresAt ?? now.add(const Duration(seconds: 30)),
    );
  }

  List<RingSheetRow> rows({
    List<RingSheetMember> members = const [ada, grace, cara],
    Set<UserId> participantIds = const {},
    UserId? signedInUserId,
    List<MemberRing> rings = const [],
    DateTime? at,
  }) {
    return ringSheetRows(
      members: members,
      participantIds: participantIds,
      signedInUserId: signedInUserId,
      rings: rings,
      now: at ?? now,
    );
  }

  RingSheetRow caraRow({
    List<MemberRing> rings = const [],
    DateTime? at,
  }) {
    return rows(rings: rings, at: at).firstWhere(
      (row) => row.userId == const UserId('cara'),
    );
  }

  test('the local user with an empty participant set is not listed', () {
    final listed = rows(
      participantIds: const <UserId>{},
      signedInUserId: const UserId('ada'),
    );

    expect(listed.map((row) => row.userId), <UserId>[
      const UserId('cara'),
      const UserId('grace'),
    ]);
  });

  test('people in the call are left out, and the rest sort by nickname', () {
    final listed = rows(participantIds: <UserId>{const UserId('ada')});

    expect(listed.map((row) => row.nickname), ['Cara', 'Grace']);
    expect(listed.every((row) => row.status == null), isTrue);
    expect(listed.every((row) => row.action == RingRowAction.ring), isTrue);
    expect(listed.every((row) => row.enabled), isTrue);
  });

  test('a third ring that is still active shows Cancel', () {
    final listed = caraRow(rings: [ring(ringCount: 3)]);

    expect(listed.status, 'Ringing');
    expect(listed.action, RingRowAction.cancel);
    expect(listed.enabled, isTrue);
  });

  test('a ring counts until expiresAt, and not at that moment', () {
    final active = ring();
    expect(
      caraRow(
        rings: [active],
        at: active.expiresAt.subtract(const Duration(milliseconds: 1)),
      ).status,
      'Ringing',
    );
    expect(caraRow(rings: [active], at: active.expiresAt).status, 'No answer');
  });

  test('three rings that are no longer active stay disabled', () {
    final listed = caraRow(
      rings: [
        ring(
          ringCount: 3,
          expiresAt: now.subtract(const Duration(seconds: 1)),
        ),
      ],
    );

    expect(listed.status, 'Rung 3 times');
    expect(listed.action, RingRowAction.ring);
    expect(listed.enabled, isFalse);
  });

  test('answered, cancelled, and a missed ring each offer Ring', () {
    final answered = caraRow(
      rings: [ring(status: RingStatus.accepted, ringCount: 1)],
    );
    expect(answered.status, isNull);
    expect(answered.action, RingRowAction.ring);
    expect(answered.enabled, isTrue);
    expect(
      caraRow(rings: [ring(status: RingStatus.cancelled, ringCount: 2)]).status,
      'Cancelled',
    );
    expect(
      caraRow(rings: [ring(status: RingStatus.accepted, ringCount: 3)]).status,
      'Rung 3 times',
    );
    final missed = caraRow(
      rings: [
        ring(
          ringCount: 2,
          expiresAt: now.subtract(const Duration(seconds: 1)),
        ),
      ],
    );
    expect(missed.status, 'No answer');
    expect(missed.action, RingRowAction.ring);
    expect(missed.enabled, isTrue);
  });

  test('No answer and Cancelled clear at expiresAt plus two minutes', () {
    final expires = now.subtract(const Duration(seconds: 30));
    final clearAt = expires.add(ringSheetRecent);
    final justBefore = clearAt.subtract(const Duration(milliseconds: 1));
    expect(
      caraRow(
        rings: [ring(expiresAt: expires)],
        at: justBefore,
      ).status,
      'No answer',
    );
    expect(
      caraRow(rings: [ring(expiresAt: expires)], at: clearAt).status,
      isNull,
    );
    expect(
      caraRow(
        rings: [ring(status: RingStatus.cancelled, expiresAt: expires)],
        at: justBefore,
      ).status,
      'Cancelled',
    );
    expect(
      caraRow(
        rings: [ring(status: RingStatus.cancelled, expiresAt: expires)],
        at: clearAt,
      ).status,
      isNull,
    );
    expect(
      caraRow(
        rings: [ring(status: RingStatus.cancelled, expiresAt: expires)],
        at: clearAt,
      ).action,
      RingRowAction.ring,
    );
  });

  test('a third ring that ended still says Rung 3 times after two minutes', () {
    final expires = now.subtract(const Duration(minutes: 3));
    final listed = caraRow(
      rings: [ring(ringCount: 3, expiresAt: expires)],
      at: expires.add(ringSheetRecent),
    );

    expect(listed.status, 'Rung 3 times');
    expect(listed.action, RingRowAction.ring);
    expect(listed.enabled, isFalse);
  });
}
