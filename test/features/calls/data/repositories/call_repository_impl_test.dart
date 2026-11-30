import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_async/fake_async.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/call_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/call_functions_data_source.dart';
import 'package:moonbase_skeleton/features/calls/data/models/call_model.dart';
import 'package:moonbase_skeleton/features/calls/data/models/live_call_batch.dart';
import 'package:moonbase_skeleton/features/calls/data/repositories/call_repository_impl.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';

void main() {
  late _Watch watch;
  late _Join join;
  late CallRepositoryImpl repo;
  final scope = CallScope.base('b1'.bid);

  setUp(() {
    watch = _Watch();
    join = _Join();
    repo = CallRepositoryImpl(watch: watch, join: join);
  });

  tearDown(() => watch.close());

  test('watchLiveCall maps the call and fromCache', () async {
    final feeds = <LiveCallFeed>[];
    final sub = repo.watchLiveCall(scope).listen(feeds.add);

    watch.add(LiveCallBatch(
      call: CallModel(
        id: 'c1',
        baseId: 'b1',
        status: CallStatus.live,
        createdBy: 'u1',
        createdAt: DateTime.utc(2026, 1, 2),
      ),
      fromCache: true,
    ));
    await Future<void>.delayed(Duration.zero);
    expect(feeds.single.fromCache, isTrue);
    expect(feeds.single.call?.id, 'c1'.cid);
    expect(feeds.single.call?.status, CallStatus.live);
    expect(feeds.single.call?.createdBy, 'u1'.uid);

    watch.add(const LiveCallBatch(call: null, fromCache: false));
    await Future<void>.delayed(Duration.zero);
    expect(feeds.last.call, isNull);
    expect(feeds.last.fromCache, isFalse);
    await sub.cancel();
  });

  test('watchLiveCall maps a stream error to a Failure', () async {
    final completer = Completer<Object>();
    final sub = repo.watchLiveCall(scope).listen(
          (_) {},
          onError: completer.complete,
        );
    watch.addError(
      FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
    );
    final error = await completer.future;
    expect(error, isA<NetworkFailure>());
    await sub.cancel();
  });

  test('joinCall returns the ticket and forwards an optional call id',
      () async {
    const ticket = CallTicket(
      callId: 'c1',
      url: 'wss://livekit.example',
      token: 'token',
    );
    join.ticket = ticket;

    final started = await repo.joinCall(scope);
    expect(started.match((failure) => failure, (value) => value), ticket);
    expect(join.calls.single.baseId, 'b1');
    expect(join.calls.single.callId, isNull);

    final joined = await repo.joinCall(scope, callId: 'c9'.cid);
    expect(joined.match((failure) => failure, (value) => value), ticket);
    expect(join.calls.last.callId, 'c9');
  });

  test('failed-precondition call-ended is CallEndedFailure', () async {
    join.error = _functionsError('failed-precondition', 'call-ended');
    final result = await repo.joinCall(scope);
    expect(
      result.match((failure) => failure, (_) => null),
      isA<CallEndedFailure>(),
    );
  });

  test('another failed-precondition falls through to UnknownFailure', () async {
    join.error = _functionsError('failed-precondition', 'something-else');
    final result = await repo.joinCall(scope);
    expect(
      result.match((failure) => failure, (_) => null),
      isA<UnknownFailure>(),
    );
  });

  test('permission-denied and unauthenticated are PermissionDeniedFailure',
      () async {
    join.error = _functionsError('permission-denied', 'permission-denied');
    final denied = await repo.joinCall(scope);
    expect(
      denied.match((failure) => failure, (_) => null),
      isA<PermissionDeniedFailure>(),
    );

    join.error = _functionsError('unauthenticated', 'unauthenticated');
    final signedOut = await repo.joinCall(scope);
    expect(
      signedOut.match((failure) => failure, (_) => null),
      isA<PermissionDeniedFailure>(),
    );
  });

  test('a FormatException from a malformed response is CacheFailure', () async {
    join.error = const FormatException(
      'joinCall response needs non-empty callId, url, and token',
    );
    final result = await repo.joinCall(scope);
    final failure =
        result.match((value) => value, (_) => fail('expected Left'));
    expect(failure, isA<CacheFailure>());
    expect(failure.message, 'Local data error');
  });

  test('a join that never returns is NetworkTimeoutFailure', () {
    fakeAsync((async) {
      join.hang = true;
      late Either<Failure, CallTicket> result;
      repo.joinCall(scope).then((value) => result = value);

      async.elapse(kGuardTimeout);
      async.flushMicrotasks();

      expect(result, isA<Left<Failure, CallTicket>>());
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

class _Watch implements CallWatchDataSource {
  // Broadcast so `close()` finishes when a test never subscribed. A
  // single-subscription controller's close future waits for a listener.
  final _events = StreamController<LiveCallBatch>.broadcast();

  void add(LiveCallBatch batch) => _events.add(batch);

  void addError(Object error) => _events.addError(error);

  Future<void> close() => _events.close();

  @override
  Stream<LiveCallBatch> watchLiveCall(String baseId) => _events.stream;
}

class _Join implements CallJoinDataSource {
  final calls = <({String baseId, String? callId})>[];
  CallTicket ticket =
      const CallTicket(callId: 'c1', url: 'wss://x', token: 't');
  Object? error;
  var hang = false;

  @override
  Future<CallTicket> joinCall({
    required String baseId,
    String? callId,
  }) {
    calls.add((baseId: baseId, callId: callId));
    if (hang) return Completer<CallTicket>().future;
    final thrown = error;
    if (thrown != null) return Future<CallTicket>.error(thrown);
    return Future<CallTicket>.value(ticket);
  }
}
