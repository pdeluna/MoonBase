import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_async/fake_async.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/ring_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/ring_functions_data_source.dart';
import 'package:moonbase_skeleton/features/calls/data/repositories/ring_repository_impl.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';

void main() {
  final scope = RingScope(baseId: 'base-1'.bid, callId: 'call-1'.cid);
  late _Watch watch;
  late _Ring ring;
  late RingRepositoryImpl repo;

  setUp(() {
    watch = _Watch();
    ring = _Ring();
    repo = RingRepositoryImpl(watch: watch, ring: ring);
  });

  tearDown(() => watch.close());

  test('watchRings forwards docs and maps a stream error', () async {
    final rings = <List<MemberRing>>[];
    final errors = <Object>[];
    final sub = repo.watchRings(scope).listen(rings.add, onError: errors.add);
    final doc = MemberRing(
      userId: const UserId('cara'),
      status: RingStatus.ringing,
      ringCount: 1,
      expiresAt: DateTime.utc(2026, 6, 1, 12, 0, 30),
    );

    watch.add([doc]);
    await Future<void>.delayed(Duration.zero);
    expect(rings.single, [doc]);

    watch.addError(
      FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
    );
    await Future<void>.delayed(Duration.zero);
    expect(errors.single, isA<NetworkFailure>());
    await sub.cancel();
  });

  test('ringMember returns the targets', () async {
    const result = RingTargetResult(
      userId: UserId('cara'),
      outcome: RingOutcome.ringing,
      devices: 0,
    );
    ring.results = const [result];

    final rung = await repo.ringMember(scope: scope, userId: 'cara'.uid);
    expect(rung.match((failure) => failure, (value) => value), const [result]);
    expect(ring.calls.single, ('member', 'cara'));
  });

  test('failed-precondition call-ended is CallEndedFailure', () async {
    ring.error = _functionsError('failed-precondition', 'call-ended');
    final result = await repo.ringEveryone(scope: scope);
    expect(
      result.match((failure) => failure, (_) => null),
      isA<CallEndedFailure>(),
    );
    expect(ring.calls.single, ('everyone', null));
  });

  test('not-a-ring-target is NotARingTargetFailure', () async {
    ring.error = _functionsError('failed-precondition', 'not-a-ring-target');
    final result = await repo.ringMember(scope: scope, userId: 'cara'.uid);
    expect(
      result.match((failure) => failure, (_) => null),
      isA<NotARingTargetFailure>(),
    );
  });

  test('ring-all-cooldown is RingAllCooldownFailure', () async {
    ring.error = _functionsError('resource-exhausted', 'ring-all-cooldown');
    final result = await repo.ringEveryone(scope: scope);
    final failure =
        result.match((value) => value, (_) => fail('expected Left'));
    expect(failure, isA<RingAllCooldownFailure>());
    expect(failure.message, 'Wait a couple of minutes');
  });

  test('another resource-exhausted falls through to UnknownFailure', () async {
    ring.error = _functionsError('resource-exhausted', 'something-else');
    final result = await repo.cancelRing(scope: scope, userId: 'cara'.uid);
    expect(
      result.match((failure) => failure, (_) => null),
      isA<UnknownFailure>(),
    );
    expect(ring.calls.single, ('cancel', 'cara'));
  });

  test('a ring that never returns is NetworkTimeoutFailure', () {
    fakeAsync((async) {
      ring.hang = true;
      late Either<Failure, List<RingTargetResult>> result;
      repo.ringEveryone(scope: scope).then((value) => result = value);

      async.elapse(kGuardTimeout);
      async.flushMicrotasks();

      expect(
        result.match((failure) => failure, (_) => fail('expected Left')),
        isA<NetworkTimeoutFailure>(),
      );
    });
  });
}

/// The constructor is `@protected`. Tests are the only caller outside the
/// plugin library.
FirebaseFunctionsException _functionsError(String code, String message) {
  // ignore: invalid_use_of_protected_member
  return FirebaseFunctionsException(code: code, message: message);
}

class _Watch implements RingWatchDataSource {
  final _events = StreamController<List<MemberRing>>.broadcast();

  void add(List<MemberRing> rings) => _events.add(rings);

  void addError(Object error) => _events.addError(error);

  Future<void> close() => _events.close();

  @override
  Stream<List<MemberRing>> watchRings({
    required String baseId,
    required String callId,
  }) =>
      _events.stream;
}

class _Ring implements RingCallDataSource {
  final calls = <(String, String?)>[];
  List<RingTargetResult> results = const [];
  Object? error;
  var hang = false;

  Future<List<RingTargetResult>> _run(String kind, String? userId) {
    calls.add((kind, userId));
    if (hang) return Completer<List<RingTargetResult>>().future;
    final thrown = error;
    if (thrown != null) return Future<List<RingTargetResult>>.error(thrown);
    return Future<List<RingTargetResult>>.value(results);
  }

  @override
  Future<List<RingTargetResult>> ringMember({
    required String baseId,
    required String callId,
    required String userId,
  }) =>
      _run('member', userId);

  @override
  Future<List<RingTargetResult>> ringEveryone({
    required String baseId,
    required String callId,
  }) =>
      _run('everyone', null);

  @override
  Future<List<RingTargetResult>> cancelRing({
    required String baseId,
    required String callId,
    required String userId,
  }) =>
      _run('cancel', userId);
}
