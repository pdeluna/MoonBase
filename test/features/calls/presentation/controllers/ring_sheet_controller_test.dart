import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base_member.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_repository.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_sheet_rows.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/cancel_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/ring_everyone.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/ring_member.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/watch_rings.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/ring_sheet_controller.dart';

void main() {
  const scope = RingScope(baseId: BaseId('base-1'), callId: CallId('call-1'));
  const cara = UserId('cara');

  RingSheetController start(_Repo repo, {DateTime Function()? clock}) {
    return RingSheetController(
      scope: scope,
      watchRings: WatchRings(repo),
      ringMember: RingMember(repo),
      ringEveryone: RingEveryone(repo),
      cancelRing: CancelRing(repo),
      listMembers: (_) async => Right([_member(cara.value)]),
      clock: clock,
    );
  }

  test('a joined person and an already-ringing result stay quiet', () async {
    final repo = _Repo();
    final controller = start(repo);
    await Future<void>.delayed(Duration.zero);

    repo.memberResult = const Left(NotARingTargetFailure());
    await controller.ringMember(cara);
    expect(controller.state.failure, isNull);

    repo.memberResult = const Right([
      RingTargetResult(
        userId: cara,
        outcome: RingOutcome.alreadyRinging,
        devices: 0,
      ),
    ]);
    await controller.ringMember(cara);
    expect(controller.state.failure, isNull);
    expect(controller.state.unreachable, isEmpty);
    controller.dispose();
  });

  test('zero devices is kept, and a later send clears it', () async {
    final repo = _Repo();
    final controller = start(repo);
    await Future<void>.delayed(Duration.zero);

    repo.memberResult = const Right([
      RingTargetResult(userId: cara, outcome: RingOutcome.ringing, devices: 0),
    ]);
    await controller.ringMember(cara);
    expect(controller.state.unreachable, {cara});

    repo.memberResult = const Right([
      RingTargetResult(userId: cara, outcome: RingOutcome.ringing, devices: 1),
    ]);
    await controller.ringMember(cara);
    expect(controller.state.unreachable, isEmpty);
    controller.dispose();
  });

  test('a sheet failure clears when the next action starts', () async {
    final repo = _Repo();
    final controller = start(repo);
    await Future<void>.delayed(Duration.zero);

    repo.everyoneResult = const Left(RingAllCooldownFailure());
    await controller.ringEveryone();
    expect(controller.state.failure, isA<RingAllCooldownFailure>());
    expect(controller.state.failure!.message, 'Wait a couple of minutes');

    final gate = Completer<Either<Failure, List<RingTargetResult>>>();
    repo.memberResult = gate.future;
    final pending = controller.ringMember(cara);
    expect(controller.state.failure, isNull);
    expect(controller.state.busy, isTrue);

    gate.complete(const Left(NotARingTargetFailure()));
    await pending;
    expect(controller.state.failure, isNull);
    expect(controller.state.busy, isFalse);
    controller.dispose();
  });

  test('a sheet failure clears 5 seconds after it is set', () {
    fakeAsync((async) {
      final repo = _Repo();
      final controller = start(repo);
      async.flushMicrotasks();

      repo.everyoneResult = const Left(RingAllCooldownFailure());
      controller.ringEveryone();
      async.flushMicrotasks();
      expect(controller.state.failure, isA<RingAllCooldownFailure>());
      expect(controller.state.busy, isFalse);

      async.elapse(const Duration(seconds: 5));
      expect(controller.state.failure, isNull);

      repo.everyoneResult = const Left(RingAllCooldownFailure());
      controller.ringEveryone();
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 4));
      expect(controller.state.failure, isA<RingAllCooldownFailure>());

      repo.memberResult = const Left(CallConnectFailure());
      controller.ringMember(cara);
      async.flushMicrotasks();
      expect(controller.state.failure, isA<CallConnectFailure>());

      async.elapse(const Duration(seconds: 4));
      expect(controller.state.failure, isA<CallConnectFailure>());
      async.elapse(const Duration(seconds: 1));
      expect(controller.state.failure, isNull);

      controller.dispose();
      async.elapse(const Duration(seconds: 10));
    });
  });

  test('a second tap while one request is running does not send', () async {
    final repo = _Repo();
    final gate = Completer<Either<Failure, List<RingTargetResult>>>();
    repo.memberResult = gate.future;
    final controller = start(repo);
    await Future<void>.delayed(Duration.zero);

    final first = controller.ringMember(cara);
    expect(controller.state.busy, isTrue);
    final second = controller.ringMember(cara);
    gate.complete(const Right(<RingTargetResult>[]));
    await Future.wait([first, second]);

    expect(repo.memberCalls, 1);
    expect(controller.state.busy, isFalse);
    controller.dispose();
  });

  test('the sheet clock moves to the earliest expiresAt still ahead', () {
    fakeAsync((async) {
      final opened = DateTime.now();
      final repo = _Repo();
      final controller = start(repo, clock: () => DateTime.now());
      async.flushMicrotasks();

      final soon = MemberRing(
        userId: cara,
        status: RingStatus.ringing,
        ringCount: 1,
        expiresAt: opened.add(const Duration(seconds: 10)),
      );
      final later = MemberRing(
        userId: const UserId('grace'),
        status: RingStatus.ringing,
        ringCount: 3,
        expiresAt: opened.add(const Duration(seconds: 25)),
      );
      repo.rings.add([later]);
      expect(
        ringSheetRows(
          members: const [
            RingSheetMember(userId: UserId('grace'), nickname: 'Grace'),
          ],
          participantIds: const {},
          signedInUserId: null,
          rings: [later],
          now: controller.state.now,
        ).single.status,
        'Ringing',
      );

      repo.rings.add([soon, later]);
      async.elapse(const Duration(seconds: 10));

      final atSoon = ringSheetRows(
        members: const [
          RingSheetMember(userId: cara, nickname: 'Cara'),
          RingSheetMember(userId: UserId('grace'), nickname: 'Grace'),
        ],
        participantIds: const {},
        signedInUserId: null,
        rings: [soon, later],
        now: controller.state.now,
      );
      expect(atSoon[0].status, 'No answer');
      expect(atSoon[1].status, 'Ringing');
      expect(atSoon[1].action, RingRowAction.cancel);

      controller.dispose();
      async.elapse(const Duration(minutes: 1));
    });
  });

  test('the sheet clock picks the earliest future boundary', () {
    fakeAsync((async) {
      final opened = DateTime.now();
      final repo = _Repo();
      final controller = start(repo, clock: () => DateTime.now());
      async.flushMicrotasks();

      final cancelled = MemberRing(
        userId: cara,
        status: RingStatus.cancelled,
        ringCount: 1,
        expiresAt: opened.add(const Duration(minutes: 3)),
      );
      final ringing = MemberRing(
        userId: const UserId('grace'),
        status: RingStatus.ringing,
        ringCount: 1,
        expiresAt: opened.add(const Duration(seconds: 20)),
      );
      repo.rings.add([cancelled, ringing]);
      async.elapse(const Duration(seconds: 20));

      final atExpiry = _rows(controller.state.now, [cancelled, ringing]);
      expect(atExpiry[0].status, 'Cancelled');
      expect(atExpiry[1].status, 'No answer');

      async.elapse(ringSheetRecent);

      final atWindow = _rows(controller.state.now, [cancelled, ringing]);
      expect(atWindow[0].status, 'Cancelled');
      expect(atWindow[1].status, isNull);
      expect(atWindow[1].action, RingRowAction.ring);

      controller.dispose();
      async.elapse(const Duration(minutes: 5));
    });
  });
}

List<RingSheetRow> _rows(DateTime now, List<MemberRing> rings) {
  return ringSheetRows(
    members: const [
      RingSheetMember(userId: UserId('cara'), nickname: 'Cara'),
      RingSheetMember(userId: UserId('grace'), nickname: 'Grace'),
    ],
    participantIds: const {},
    signedInUserId: null,
    rings: rings,
    now: now,
  );
}

BaseMember _member(String id) {
  return BaseMember(
    userId: UserId(id),
    role: 'member',
    nickname: id,
    joinedAt: DateTime.utc(2026, 1, 1),
  );
}

class _Repo implements RingRepository {
  final rings = StreamController<List<MemberRing>>.broadcast(sync: true);
  FutureOr<Either<Failure, List<RingTargetResult>>> memberResult =
      const Right(<RingTargetResult>[]);
  FutureOr<Either<Failure, List<RingTargetResult>>> everyoneResult =
      const Right(<RingTargetResult>[]);
  var memberCalls = 0;

  @override
  Stream<List<MemberRing>> watchRings(RingScope scope) => rings.stream;

  @override
  Future<Either<Failure, List<RingTargetResult>>> ringMember({
    required RingScope scope,
    required UserId userId,
  }) {
    memberCalls += 1;
    return Future.value(memberResult);
  }

  @override
  Future<Either<Failure, List<RingTargetResult>>> ringEveryone({
    required RingScope scope,
  }) {
    return Future.value(everyoneResult);
  }

  @override
  Future<Either<Failure, List<RingTargetResult>>> cancelRing({
    required RingScope scope,
    required UserId userId,
  }) async {
    return const Right(<RingTargetResult>[]);
  }
}
