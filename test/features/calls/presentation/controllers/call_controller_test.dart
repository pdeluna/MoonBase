import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_repository.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/join_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/leave_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_camera_enabled.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_muted.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_speaker_on.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/switch_camera.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/watch_live_call.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/call_controller.dart';

class _MockJoinCall extends Mock implements JoinCall {}

class _MockLeaveCall extends Mock implements LeaveCall {}

class _MockSetMuted extends Mock implements SetMuted {}

class _MockSetSpeakerOn extends Mock implements SetSpeakerOn {}

class _MockSetCameraEnabled extends Mock implements SetCameraEnabled {}

class _MockSwitchCamera extends Mock implements SwitchCamera {}

class _FeedStream extends Stream<LiveCallFeed> {
  _FeedStream(this.seed, this.events);

  final LiveCallFeed? seed;
  final Stream<LiveCallFeed> events;

  /// Delivers [seed] by calling [onData] directly so the controller sees it
  /// before `listen` returns. A normal stream cannot, because events added
  /// inside `onListen` are buffered until after that call.
  @override
  StreamSubscription<LiveCallFeed> listen(
    void Function(LiveCallFeed event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final sub = events.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
    final seed = this.seed;
    if (seed != null) onData?.call(seed);
    return sub;
  }
}

class _Repo implements CallRepository {
  final _events = StreamController<LiveCallFeed>.broadcast(sync: true);
  LiveCallFeed? seed;

  void add(LiveCallFeed feed) => _events.add(feed);

  void addError(Object error, [StackTrace? stackTrace]) {
    _events.addError(error, stackTrace ?? StackTrace.empty);
  }

  Future<void> close() => _events.close();

  @override
  Stream<LiveCallFeed> watchLiveCall(CallScope scope) =>
      _FeedStream(seed, _events.stream);

  @override
  Future<Either<Failure, CallTicket>> joinCall(
    CallScope scope, {
    CallId? callId,
  }) {
    throw StateError('join goes through JoinCall');
  }
}

class _Media implements CallMediaSession {
  CallSessionSnapshot _current =
      const CallSessionSnapshot(state: CallSessionState.idle);
  void Function()? onReadCurrent;

  @override
  CallSessionSnapshot get current {
    onReadCurrent?.call();
    return _current;
  }

  set current(CallSessionSnapshot value) => _current = value;

  @override
  List<CallParticipant> currentParticipants = const [];
  final snapshotEvents =
      StreamController<CallSessionSnapshot>.broadcast(sync: true);
  final participantEvents =
      StreamController<List<CallParticipant>>.broadcast(sync: true);
  var connects = 0;
  void Function()? afterEmit;

  void emit(
    CallSessionSnapshot snapshot, {
    List<CallParticipant>? participants,
  }) {
    current = snapshot;
    if (participants != null) {
      currentParticipants = List<CallParticipant>.unmodifiable(participants);
    }
    snapshotEvents.add(snapshot);
    afterEmit?.call();
  }

  @override
  Stream<CallSessionSnapshot> get snapshots => snapshotEvents.stream;

  @override
  Stream<List<CallParticipant>> get participants => participantEvents.stream;

  @override
  Future<void> connect(CallTicket ticket) async {
    connects += 1;
    final id = CallId(ticket.callId);
    emit(CallSessionSnapshot(
      state: CallSessionState.connecting,
      callId: id,
    ));
    emit(CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: id,
    ));
  }

  @override
  Future<void> leave() async {}

  @override
  Future<void> setMicEnabled(bool enabled) async {}

  @override
  Future<void> setSpeakerOn(bool on) async {}

  @override
  Future<void> setCameraEnabled(bool enabled) async {}

  @override
  Future<void> switchCamera() async {}

  Future<void> close() async {
    await snapshotEvents.close();
    await participantEvents.close();
  }
}

const _local = CallParticipant(
  userId: UserId('alice'),
  displayName: 'Ada',
  isLocal: true,
  isSpeaking: false,
  isMuted: false,
);

Call _liveCall(CallScope scope, CallId id) {
  return Call(
    id: id,
    scope: scope,
    status: CallStatus.live,
    createdBy: const UserId('alice'),
    createdAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(
      JoinCallParams(scope: CallScope.base(const BaseId('fallback'))),
    );
    registerFallbackValue(const NoParams());
    registerFallbackValue(const SetMutedParams(muted: false));
    registerFallbackValue(const SetSpeakerOnParams(on: false));
    registerFallbackValue(const SetCameraEnabledParams(enabled: false));
  });

  late _Repo repo;
  late _Media media;
  late _MockJoinCall join;
  late _MockLeaveCall leave;
  late _MockSetMuted mute;
  late _MockSetSpeakerOn speaker;
  late _MockSetCameraEnabled setCamera;
  late _MockSwitchCamera flipCamera;
  late CallScope scope;
  CallController? controller;

  CallController build({CallScope? forScope}) {
    final next = CallController(
      scope: forScope ?? scope,
      watchLiveCall: WatchLiveCall(repo),
      joinCall: join,
      leaveCall: leave,
      setMuted: mute,
      setSpeakerOn: speaker,
      setCameraEnabled: setCamera,
      switchCamera: flipCamera,
      media: media,
    );
    controller = next;
    return next;
  }

  setUp(() {
    repo = _Repo();
    media = _Media();
    join = _MockJoinCall();
    leave = _MockLeaveCall();
    mute = _MockSetMuted();
    speaker = _MockSetSpeakerOn();
    setCamera = _MockSetCameraEnabled();
    flipCamera = _MockSwitchCamera();
    scope = CallScope.base('base-1'.bid);
  });

  tearDown(() async {
    controller?.dispose();
    controller = null;
    await repo.close();
    await media.close();
  });

  test('the live-call stream updates state, including fromCache', () {
    final call = _liveCall(scope, const CallId('call-1'));
    final c = build();

    repo.add(LiveCallFeed(call: call, fromCache: true));
    expect(c.state.liveCall.requireValue.fromCache, isTrue);
    expect(c.state.liveCall.requireValue.call, call);

    repo.add(LiveCallFeed(call: call, fromCache: false));
    expect(c.state.liveCall.requireValue.fromCache, isFalse);
    expect(c.state.liveCall.requireValue.call, call);
    expect(c.state.session, CallSessionState.idle);
  });

  test('a first join shows connecting then connected while the feed is empty',
      () async {
    const ticket =
        CallTicket(callId: 'call-1', url: 'wss://example', token: 't');
    const callId = CallId('call-1');
    final gate = Completer<Either<Failure, CallTicket>>();
    when(() => join(any())).thenAnswer((_) => gate.future);
    final c = build();
    final seen = <CallSessionState>[];
    media.afterEmit = () => seen.add(c.state.session);

    final pending = c.join();
    media.emit(const CallSessionSnapshot(
      state: CallSessionState.connecting,
      callId: callId,
    ));
    expect(c.state.session, CallSessionState.connecting);
    expect(c.state.liveCall.isLoading, isTrue);

    media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: callId,
      ),
      participants: const [_local],
    );
    expect(c.state.session, CallSessionState.connected);
    expect(c.state.participants, const [_local]);
    expect(seen, [
      CallSessionState.connecting,
      CallSessionState.connected,
    ]);

    gate.complete(const Right(ticket));
    await pending;
    expect(c.state.session, CallSessionState.connected);
    expect(c.state.liveCall.isLoading, isTrue);
  });

  test('a second join during the first is ignored with no CallBusyFailure',
      () async {
    const ticket =
        CallTicket(callId: 'call-1', url: 'wss://example', token: 't');
    final gate = Completer<Either<Failure, CallTicket>>();
    when(() => join(any())).thenAnswer((_) => gate.future);
    final c = build();

    final pending = c.join();
    media.emit(const CallSessionSnapshot(
      state: CallSessionState.connecting,
      callId: CallId('call-1'),
    ));
    expect(c.state.session, CallSessionState.connecting);
    expect(c.state.liveCall.isLoading, isTrue);

    await c.join();
    verify(() => join(any())).called(1);
    expect(c.state.lastFailure, isNull);

    media.emit(const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('call-1'),
    ));
    gate.complete(const Right(ticket));
    await pending;
    expect(c.state.session, CallSessionState.connected);
  });

  test('a failed join returns to idle and emits one failure event', () async {
    const failure = CallConnectFailure();
    final c = build();
    final seen = <CallSessionState>[];
    media.afterEmit = () => seen.add(c.state.session);
    when(() => join(any())).thenAnswer((_) async {
      media.emit(const CallSessionSnapshot(
        state: CallSessionState.connecting,
        callId: CallId('call-1'),
      ));
      return const Left(failure);
    });

    await c.join();

    expect(seen, [CallSessionState.connecting]);
    expect(c.state.session, CallSessionState.idle);
    expect(c.state.participants, isEmpty);
    expect(c.state.lastFailure?.seq, 1);
    expect(c.state.lastFailure?.failure, isA<CallConnectFailure>());
    expect(
      c.state.lastFailure?.failure.message,
      "Couldn't connect to the call. Try again or switch networks.",
    );
    verify(() => join(any())).called(1);
  });

  test('mute and speaker change only after the port call succeeds', () async {
    final c = build();
    when(() => mute(any())).thenAnswer((_) async => const Right(Unit.instance));
    when(() => speaker(any()))
        .thenAnswer((_) async => const Right(Unit.instance));

    await c.toggleMute();
    await c.toggleSpeaker();

    expect(c.state.isMuted, isTrue);
    expect(c.state.isSpeakerOn, isTrue);
    final muted =
        verify(() => mute(captureAny())).captured.single as SetMutedParams;
    final spoken = verify(() => speaker(captureAny())).captured.single
        as SetSpeakerOnParams;
    expect(muted.muted, isTrue);
    expect(spoken.on, isTrue);

    when(() => mute(any())).thenAnswer(
      (_) async => const Left(CallConnectFailure()),
    );
    when(() => speaker(any())).thenAnswer(
      (_) async => const Left(CallConnectFailure()),
    );
    await c.toggleMute();
    await c.toggleSpeaker();

    expect(c.state.isMuted, isTrue);
    expect(c.state.isSpeakerOn, isTrue);
  });

  test('dispose cancels subscriptions and does not leave', () {
    final c = build();
    repo.add(const LiveCallFeed(call: null, fromCache: true));
    expect(c.state.liveCall.requireValue.fromCache, isTrue);

    c.dispose();
    controller = null;
    expect(
      () {
        repo.add(const LiveCallFeed(call: null, fromCache: false));
        media.emit(const CallSessionSnapshot(
          state: CallSessionState.connected,
          callId: CallId('call-other'),
        ));
      },
      returnsNormally,
    );
    verifyNever(() => leave(any()));
  });

  test(
      'base B stays idle while the session is connected to base A, and join '
      'emits CallBusyFailure without calling the use case', () async {
    media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('call-a'),
    );
    media.currentParticipants = const [_local];
    final c = build(forScope: CallScope.base('base-b'.bid));

    expect(c.state.session, CallSessionState.idle);
    expect(c.state.participants, isEmpty);

    media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-a'),
      ),
      participants: const [_local],
    );
    expect(c.state.session, CallSessionState.idle);
    expect(c.state.participants, isEmpty);

    await c.join();

    expect(c.state.lastFailure?.failure, isA<CallBusyFailure>());
    expect(
      c.state.lastFailure?.failure.message,
      "You're already in a call in another base. Leave it first.",
    );
    verifyNever(() => join(any()));
  });

  test(
      'a controller created while its call is already connected starts '
      'connected from current', () {
    const callId = CallId('call-1');
    media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    media.currentParticipants = const [_local];
    repo.seed = LiveCallFeed(call: _liveCall(scope, callId), fromCache: false);

    final c = build();

    expect(c.state.session, CallSessionState.connected);
    expect(c.state.participants, const [_local]);
    expect(c.state.liveCall.requireValue.call?.id, callId);
  });

  test(
      'a session that emits connected before connect returns does not '
      'double-join', () async {
    const ticket =
        CallTicket(callId: 'call-1', url: 'wss://example', token: 't');
    when(() => join(any())).thenAnswer((_) async {
      await media.connect(ticket);
      return const Right(ticket);
    });
    final c = build();
    final seen = <CallSessionState>[];
    media.afterEmit = () => seen.add(c.state.session);

    await c.join();
    expect(seen, [
      CallSessionState.connecting,
      CallSessionState.connected,
    ]);
    expect(c.state.session, CallSessionState.connected);
    expect(c.state.liveCall.isLoading, isTrue);

    await c.join();

    verify(() => join(any())).called(1);
    expect(media.connects, 1);
    expect(c.state.lastFailure, isNull);
    expect(c.state.session, CallSessionState.connected);
  });

  test('mute then session end shows unmuted and speaker off', () async {
    const ticket =
        CallTicket(callId: 'call-1', url: 'wss://example', token: 't');
    when(() => join(any())).thenAnswer((_) async {
      media.emit(const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-1'),
      ));
      return const Right(ticket);
    });
    when(() => mute(any())).thenAnswer((_) async => const Right(Unit.instance));
    when(() => speaker(any()))
        .thenAnswer((_) async => const Right(Unit.instance));
    final c = build();

    await c.join();
    await c.toggleMute();
    await c.toggleSpeaker();
    expect(c.state.isMuted, isTrue);
    expect(c.state.isSpeakerOn, isTrue);

    media.emit(const CallSessionSnapshot(state: CallSessionState.ended));

    expect(c.state.session, CallSessionState.idle);
    expect(c.state.isMuted, isFalse);
    expect(c.state.isSpeakerOn, isFalse);
  });

  test('after the session ends, a different call is not treated as ours',
      () async {
    const ticket =
        CallTicket(callId: 'call-a', url: 'wss://example', token: 'a');
    when(() => join(any())).thenAnswer((_) async {
      media.emit(const CallSessionSnapshot(
        state: CallSessionState.connecting,
        callId: CallId('call-a'),
      ));
      media.emit(const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-a'),
      ));
      return const Right(ticket);
    });
    final c = build();
    await c.join();
    expect(c.state.session, CallSessionState.connected);
    expect(c.state.liveCall.isLoading, isTrue);

    media.emit(const CallSessionSnapshot(state: CallSessionState.ended));
    expect(c.state.session, CallSessionState.idle);

    media.emit(const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('call-b'),
    ));
    expect(c.state.session, CallSessionState.idle);
    expect(c.state.participants, isEmpty);

    await c.join();
    expect(c.state.lastFailure?.failure, isA<CallBusyFailure>());
    verify(() => join(any())).called(1);
  });

  test(
      'isJoining is true while join runs and false before the success '
      'snapshot is read', () async {
    const ticket =
        CallTicket(callId: 'call-1', url: 'wss://example', token: 't');
    final gate = Completer<Either<Failure, CallTicket>>();
    when(() => join(any())).thenAnswer((_) => gate.future);
    final c = build();

    final pending = c.join();
    expect(c.state.isJoining, isTrue);

    final joiningAtRead = <bool>[];
    media.onReadCurrent = () => joiningAtRead.add(c.state.isJoining);
    gate.complete(const Right(ticket));
    await pending;

    expect(joiningAtRead, isNotEmpty);
    expect(joiningAtRead, everyElement(isFalse));
    expect(c.state.isJoining, isFalse);
  });

  test('a feed error is stored as AsyncValue.error', () {
    final c = build();
    final error = Exception('permission-denied');

    repo.addError(error);

    expect(c.state.liveCall, isA<AsyncError<LiveCallFeed>>());
    expect(c.state.liveCall.error, same(error));
  });

  test(
      'isJoining is true while join runs and false before the failure '
      'snapshot is read', () async {
    final gate = Completer<Either<Failure, CallTicket>>();
    when(() => join(any())).thenAnswer((_) => gate.future);
    final c = build();

    final pending = c.join();
    expect(c.state.isJoining, isTrue);

    final joiningAtRead = <bool>[];
    media.onReadCurrent = () => joiningAtRead.add(c.state.isJoining);
    gate.complete(const Left(CallConnectFailure()));
    await pending;

    expect(joiningAtRead, isNotEmpty);
    expect(joiningAtRead, everyElement(isFalse));
    expect(c.state.isJoining, isFalse);
    expect(c.state.session, CallSessionState.idle);
    expect(c.state.lastFailure?.failure, isA<CallConnectFailure>());
  });

  test(
      'connected sets connectedSince; reconnecting keeps it; idle clears it; '
      'a new call id resets it', () async {
    const ticket1 =
        CallTicket(callId: 'call-1', url: 'wss://example', token: 't');
    when(() => join(any())).thenAnswer((_) async {
      media.emit(const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-1'),
      ));
      return const Right(ticket1);
    });
    final c = build();

    await c.join();
    final DateTime? first = c.state.connectedSince;
    expect(first, isNotNull);

    media.emit(const CallSessionSnapshot(
      state: CallSessionState.reconnecting,
      callId: CallId('call-1'),
    ));
    expect(c.state.connectedSince, same(first));

    media.emit(const CallSessionSnapshot(state: CallSessionState.ended));
    expect(c.state.connectedSince, isNull);

    const ticket2 =
        CallTicket(callId: 'call-2', url: 'wss://example', token: 't');
    when(() => join(any())).thenAnswer((_) async {
      media.emit(const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-2'),
      ));
      return const Right(ticket2);
    });
    await c.join();
    final DateTime? second = c.state.connectedSince;
    expect(second, isNotNull);
    expect(second, isNot(same(first)));
  });

  test('isCameraOn reads only the local participant', () {
    repo.seed = LiveCallFeed(
      call: _liveCall(scope, const CallId('call-1')),
      fromCache: false,
    );
    final c = build();
    expect(c.state.isCameraOn, isFalse);

    media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-1'),
      ),
      participants: const [
        CallParticipant(
          userId: UserId('alice'),
          displayName: 'Ada',
          isLocal: true,
          isSpeaking: false,
          isMuted: false,
          isCameraOn: true,
        ),
      ],
    );
    expect(c.state.isCameraOn, isTrue);

    media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-1'),
      ),
      participants: const [
        CallParticipant(
          userId: UserId('alice'),
          displayName: 'Ada',
          isLocal: true,
          isSpeaking: false,
          isMuted: false,
        ),
        CallParticipant(
          userId: UserId('bob'),
          displayName: 'Bob',
          isLocal: false,
          isSpeaking: false,
          isMuted: false,
          isCameraOn: true,
        ),
      ],
    );
    expect(c.state.isCameraOn, isFalse);
  });

  test('toggleCamera enables while changing, then clears the flag', () async {
    final gate = Completer<Either<Failure, Unit>>();
    when(() => setCamera(any())).thenAnswer((_) => gate.future);
    repo.seed = LiveCallFeed(
      call: _liveCall(scope, const CallId('call-1')),
      fromCache: false,
    );
    final c = build();
    media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-1'),
      ),
      participants: const [_local],
    );

    final pending = c.toggleCamera();
    expect(c.state.isCameraChanging, isTrue);
    final params = verify(() => setCamera(captureAny())).captured.single
        as SetCameraEnabledParams;
    expect(params.enabled, isTrue);

    gate.complete(const Right(Unit.instance));
    await pending;
    expect(c.state.isCameraChanging, isFalse);
  });

  test('a second toggleCamera while changing is ignored', () async {
    final gate = Completer<Either<Failure, Unit>>();
    when(() => setCamera(any())).thenAnswer((_) => gate.future);
    repo.seed = LiveCallFeed(
      call: _liveCall(scope, const CallId('call-1')),
      fromCache: false,
    );
    final c = build();
    media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-1'),
      ),
      participants: const [_local],
    );

    final pending = c.toggleCamera();
    await c.toggleCamera();
    verify(() => setCamera(any())).called(1);

    gate.complete(const Right(Unit.instance));
    await pending;
  });

  test('CameraPermissionFailure lands in lastFailure and clears changing',
      () async {
    when(() => setCamera(any())).thenAnswer(
      (_) async => const Left(CameraPermissionFailure()),
    );
    repo.seed = LiveCallFeed(
      call: _liveCall(scope, const CallId('call-1')),
      fromCache: false,
    );
    final c = build();
    media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-1'),
      ),
      participants: const [_local],
    );

    await c.toggleCamera();

    expect(c.state.isCameraChanging, isFalse);
    expect(c.state.lastFailure?.failure, isA<CameraPermissionFailure>());
  });

  test('switchCamera reaches the use case', () async {
    when(() => flipCamera(any()))
        .thenAnswer((_) async => const Right(Unit.instance));
    final c = build();

    await c.switchCamera();

    verify(() => flipCamera(any())).called(1);
  });
}
