import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/media/call_media_driver.dart';
import 'package:moonbase_skeleton/features/calls/data/media/livekit_call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';

const _ticket = CallTicket(
  callId: 'call-1',
  url: 'wss://livekit.example',
  token: 'super-secret-token',
);

const _ada = CallMediaDriverParticipant(
  identity: 'ada',
  name: 'Ada',
  isLocal: true,
  isSpeaking: false,
  isMuted: true,
);

void main() {
  late _Driver driver;
  late LiveKitCallMediaSession session;
  late List<CallSessionSnapshot> snapshots;

  setUp(() {
    driver = _Driver();
    session = LiveKitCallMediaSession(driver: driver);
    snapshots = <CallSessionSnapshot>[];
    session.snapshots.listen((snapshot) {
      expect(session.current, snapshot);
      snapshots.add(snapshot);
    });
    session.participants.listen((people) {
      expect(session.currentParticipants, people);
    });
  });

  test('connecting is emitted before the driver connects', () async {
    driver.beforeConnect = () {
      expect(session.current.state, CallSessionState.connecting);
      expect(session.current.callId, const CallId('call-1'));
      expect(driver.operations, isEmpty);
    };

    await session.connect(_ticket);

    expect(driver.operations.first, 'connect');
    expect(session.current.state, CallSessionState.connected);
  });

  test('connected is emitted before connect returns', () async {
    var connectReturned = false;
    session.snapshots.listen((snapshot) {
      if (snapshot.state == CallSessionState.connected) {
        expect(connectReturned, isFalse);
        expect(session.current, snapshot);
      }
    });

    await session.connect(_ticket);
    connectReturned = true;

    expect(session.current.state, CallSessionState.connected);
    expect(session.current.callId, const CallId('call-1'));
  });

  test('connect enables the mic and then selects the earpiece', () async {
    await session.connect(_ticket);

    expect(
      driver.operations,
      ['connect', 'mic-on', 'speaker:false'],
    );
  });

  test(
    'a failed connect disconnects, emits idle, then throws CallConnectFailure',
    () async {
      driver.connectError = StateError('socket closed');
      var threw = false;
      session.snapshots.listen((snapshot) {
        if (snapshot.state == CallSessionState.idle && snapshots.length > 1) {
          expect(threw, isFalse);
          expect(driver.disconnects, 1);
          expect(snapshot.callId, isNull);
          expect(session.currentParticipants, isEmpty);
        }
      });

      await expectLater(
        session.connect(_ticket),
        throwsA(isA<CallConnectFailure>()),
      );
      threw = true;

      expect(
        snapshots.map((snapshot) => snapshot.state),
        [CallSessionState.connecting, CallSessionState.idle],
      );
      expect(session.current.state, CallSessionState.idle);
      expect(driver.operations, contains('disconnect'));
    },
  );

  test('a microphone denial disconnects and throws MicrophonePermissionFailure',
      () async {
    driver.micError = MicrophoneAccessDeniedException('NotAllowedError');

    await expectLater(
      session.connect(_ticket),
      throwsA(isA<MicrophonePermissionFailure>()),
    );

    expect(
      snapshots.map((snapshot) => snapshot.state),
      [CallSessionState.connecting, CallSessionState.idle],
    );
    expect(driver.disconnects, 1);
    expect(driver.operations, isNot(contains('speaker:false')));
    expect(session.currentParticipants, isEmpty);
  });

  test('a connect failure log redacts the token', () async {
    final logs = <String>[];
    final previous = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    addTearDown(() => debugPrint = previous);
    driver.connectError = StateError('leaked super-secret-token');

    await expectLater(
      session.connect(_ticket),
      throwsA(isA<CallConnectFailure>()),
    );

    final log = logs.join('\n');
    expect(log, contains('[redacted]'));
    expect(log, isNot(contains('super-secret-token')));
  });

  test('a disconnect during the microphone step fails the connect', () async {
    driver.micBody = () async {
      driver.emit(const CallMediaDisconnected());
    };

    await expectLater(
      session.connect(_ticket),
      throwsA(isA<CallConnectFailure>()),
    );

    expect(
      snapshots.map((snapshot) => snapshot.state),
      [CallSessionState.connecting, CallSessionState.idle],
    );
    expect(session.current.callId, isNull);
    expect(driver.disconnects, 1);
  });

  test('a reconnecting event during the microphone step is ignored', () async {
    driver.micBody = () async {
      driver.emit(const CallMediaReconnecting());
    };

    await session.connect(_ticket);

    expect(session.current.state, CallSessionState.connected);
    expect(
      snapshots.map((snapshot) => snapshot.state),
      [CallSessionState.connecting, CallSessionState.connected],
    );
  });

  test('leave while connect is pending completes normally', () async {
    driver.blockConnect = Completer<void>();
    final pending = session.connect(_ticket);
    expect(session.current.state, CallSessionState.connecting);

    await session.leave();
    await expectLater(pending, completes);

    expect(
      snapshots.map((snapshot) => snapshot.state),
      [CallSessionState.connecting, CallSessionState.ended],
    );
    expect(session.current.callId, isNull);
    expect(session.currentParticipants, isEmpty);
    expect(driver.disconnects, greaterThan(0));
  });

  test('leave while connecting does not log the failure', () async {
    final logs = <String>[];
    final previous = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    addTearDown(() => debugPrint = previous);
    driver.blockConnect = Completer<void>();
    driver.connectError = StateError('leaked super-secret-token');
    final pending = session.connect(_ticket);

    await session.leave();
    await expectLater(pending, completes);

    expect(logs, isEmpty);
  });

  test('leave emits ended once when a disconnected event follows', () async {
    await session.connect(_ticket);

    await session.leave();
    driver.emit(const CallMediaDisconnected());

    expect(
      snapshots.where((snapshot) => snapshot.state == CallSessionState.ended),
      hasLength(1),
    );
    expect(session.current.state, CallSessionState.ended);
    expect(session.currentParticipants, isEmpty);
  });

  test('a remote disconnect emits ended once and releases the room', () async {
    await session.connect(_ticket);
    driver.participants = [_ada];
    driver.emit(const CallMediaParticipantsChanged());

    driver.emit(const CallMediaDisconnected());
    driver.emit(const CallMediaDisconnected());

    expect(
      snapshots.where((snapshot) => snapshot.state == CallSessionState.ended),
      hasLength(1),
    );
    expect(session.current.callId, isNull);
    expect(session.currentParticipants, isEmpty);
    expect(driver.disconnects, 1);
  });

  test('leave while idle does nothing', () async {
    await session.leave();

    expect(snapshots, isEmpty);
    expect(driver.disconnects, 0);
    expect(session.current.state, CallSessionState.idle);
  });

  test('reconnecting and reconnected keep the same call id', () async {
    await session.connect(_ticket);
    final callId = session.current.callId;

    driver.emit(const CallMediaReconnecting());
    expect(session.current.state, CallSessionState.reconnecting);
    expect(session.current.callId, callId);

    driver.emit(const CallMediaReconnected());
    expect(session.current.state, CallSessionState.connected);
    expect(session.current.callId, callId);
  });

  test('the participant event after reconnect replaces the list', () async {
    const bob = CallMediaDriverParticipant(
      identity: 'bob',
      name: 'Bob',
      isLocal: false,
      isSpeaking: false,
      isMuted: false,
    );
    driver.participants = const [_ada];
    await session.connect(_ticket);
    expect(session.currentParticipants, hasLength(1));

    driver.emit(const CallMediaReconnecting());
    driver.participants = const [_ada, bob];
    driver.emit(const CallMediaReconnected());

    expect(session.current.state, CallSessionState.connected);
    expect(session.currentParticipants, hasLength(1));

    driver.emit(const CallMediaParticipantsChanged());
    expect(
      session.currentParticipants.map((person) => person.userId),
      const [UserId('ada'), UserId('bob')],
    );
  });

  test('connected reads driver participants without a participant event',
      () async {
    driver.participants = const [
      _ada,
      CallMediaDriverParticipant(
        identity: '',
        name: 'ghost',
        isLocal: false,
        isSpeaking: false,
        isMuted: false,
      ),
    ];

    await session.connect(_ticket);

    expect(driver.participantPushes, 0);
    expect(session.currentParticipants, [
      const CallParticipant(
        userId: UserId('ada'),
        displayName: 'Ada',
        isLocal: true,
        isSpeaking: false,
        isMuted: true,
      ),
    ]);
  });

  test('participant join, mute, speaking, and leave update the session',
      () async {
    const bob = CallMediaDriverParticipant(
      identity: 'bob',
      name: 'Bob',
      isLocal: false,
      isSpeaking: false,
      isMuted: false,
    );
    driver.participants = const [_ada];
    await session.connect(_ticket);

    driver.participants = const [_ada, bob];
    driver.emit(const CallMediaParticipantsChanged());
    expect(session.currentParticipants.map((person) => person.userId), [
      const UserId('ada'),
      const UserId('bob'),
    ]);

    driver.participants = const [
      _ada,
      CallMediaDriverParticipant(
        identity: 'bob',
        name: 'Bob',
        isLocal: false,
        isSpeaking: true,
        isMuted: true,
      ),
    ];
    driver.emit(const CallMediaParticipantsChanged());
    expect(session.currentParticipants[1].isSpeaking, isTrue);
    expect(session.currentParticipants[1].isMuted, isTrue);

    driver.participants = const [_ada];
    driver.emit(const CallMediaParticipantsChanged());
    expect(session.currentParticipants, hasLength(1));
  });

  test('toggles throw CallEndedFailure when the session is not in a call',
      () async {
    expect(
      () => session.setMicEnabled(true),
      throwsA(isA<CallEndedFailure>()),
    );
    expect(
      () => session.setSpeakerOn(false),
      throwsA(isA<CallEndedFailure>()),
    );

    await session.connect(_ticket);
    await session.leave();

    expect(
      () => session.setMicEnabled(false),
      throwsA(isA<CallEndedFailure>()),
    );
    expect(
      () => session.setSpeakerOn(true),
      throwsA(isA<CallEndedFailure>()),
    );
    expect(driver.operations, isNot(contains('mic-off')));
    expect(driver.operations, isNot(contains('speaker:true')));
  });

  test('toggles throw CallEndedFailure while connecting', () async {
    driver.blockConnect = Completer<void>();
    final pending = session.connect(_ticket);

    expect(
      () => session.setMicEnabled(true),
      throwsA(isA<CallEndedFailure>()),
    );

    await session.leave();
    await expectLater(pending, completes);
  });

  test('toggles reach the driver while reconnecting', () async {
    await session.connect(_ticket);
    driver.emit(const CallMediaReconnecting());

    await session.setMicEnabled(false);
    await session.setSpeakerOn(true);

    expect(driver.operations, contains('mic-off'));
    expect(driver.operations, contains('speaker:true'));
  });

  test('camera and screen-share flags pass through to CallParticipant',
      () async {
    driver.participants = const [
      CallMediaDriverParticipant(
        identity: 'ada',
        name: 'Ada',
        isLocal: true,
        isSpeaking: false,
        isMuted: false,
        isCameraOn: true,
        isScreenSharing: false,
      ),
    ];
    await session.connect(_ticket);

    expect(
      session.currentParticipants.single,
      const CallParticipant(
        userId: UserId('ada'),
        displayName: 'Ada',
        isLocal: true,
        isSpeaking: false,
        isMuted: false,
        isCameraOn: true,
        isScreenSharing: false,
      ),
    );
  });

  test('setCameraEnabled reaches the driver while connected', () async {
    await session.connect(_ticket);

    await session.setCameraEnabled(true);

    expect(driver.operations, contains('camera-on'));
  });

  test('setCameraEnabled throws CallEndedFailure before connect', () async {
    await expectLater(
      session.setCameraEnabled(true),
      throwsA(isA<CallEndedFailure>()),
    );
    expect(driver.operations, isNot(contains('camera-on')));
  });

  test(
    'CameraAccessDeniedException becomes CameraPermissionFailure',
    () async {
      await session.connect(_ticket);
      driver.cameraError = CameraAccessDeniedException('NotAllowedError');

      await expectLater(
        session.setCameraEnabled(true),
        throwsA(isA<CameraPermissionFailure>()),
      );
    },
  );

  test('switchCamera reaches the driver while connected', () async {
    await session.connect(_ticket);

    await session.switchCamera();

    expect(driver.operations, contains('switch-camera'));
  });

  test('switchCamera throws CallEndedFailure before connect', () {
    expect(
      () => session.switchCamera(),
      throwsA(isA<CallEndedFailure>()),
    );
    expect(driver.operations, isNot(contains('switch-camera')));
  });

  test('connect never turns the camera on', () async {
    await session.connect(_ticket);

    expect(driver.operations, ['connect', 'mic-on', 'speaker:false']);
    expect(driver.operations, isNot(contains('camera-on')));
  });

  test('a connect that never returns fails after the time limit', () async {
    driver.hangConnect = true;
    final timed = LiveKitCallMediaSession(
      driver: driver,
      connectTimeout: const Duration(milliseconds: 20),
    );

    await expectLater(
      timed.connect(_ticket),
      throwsA(isA<CallConnectFailure>()),
    );
    expect(timed.current.state, CallSessionState.idle);
    expect(driver.operations, ['connect', 'disconnect']);
  });

  test('a mic step that never returns fails after the time limit', () async {
    driver.micBody = () => Completer<void>().future;
    final timed = LiveKitCallMediaSession(
      driver: driver,
      micTimeout: const Duration(milliseconds: 20),
    );

    await expectLater(
      timed.connect(_ticket),
      throwsA(isA<CallConnectFailure>()),
    );
    expect(timed.current.state, CallSessionState.idle);
    expect(driver.operations, ['connect', 'mic-on', 'disconnect']);
  });

  test('a timed-out connect can be retried', () async {
    driver.hangConnect = true;
    final timed = LiveKitCallMediaSession(
      driver: driver,
      connectTimeout: const Duration(milliseconds: 20),
    );

    await expectLater(
      timed.connect(_ticket),
      throwsA(isA<CallConnectFailure>()),
    );

    driver.hangConnect = false;
    driver.operations.clear();
    await timed.connect(_ticket);

    expect(timed.current.state, CallSessionState.connected);
  });
}

class _Driver implements CallMediaDriver {
  final _events = StreamController<CallMediaDriverEvent>.broadcast(sync: true);
  final operations = <String>[];

  @override
  List<CallMediaDriverParticipant> participants = const [];
  var disconnects = 0;
  var participantPushes = 0;
  Object? connectError;
  Object? micError;
  Future<void> Function()? micBody;
  Completer<void>? blockConnect;
  var hangConnect = false;
  void Function()? beforeConnect;

  @override
  Stream<CallMediaDriverEvent> get events => _events.stream;

  @override
  Future<void> connect({required String url, required String token}) async {
    beforeConnect?.call();
    operations.add('connect');
    if (hangConnect) await Completer<void>().future; // never completes
    final blocker = blockConnect;
    if (blocker != null) {
      try {
        await blocker.future;
      } finally {
        if (identical(blockConnect, blocker)) blockConnect = null;
      }
    }
    final error = connectError;
    if (error != null) throw error;
  }

  @override
  Future<void> disconnect() async {
    disconnects++;
    operations.add('disconnect');
    final blocker = blockConnect;
    if (blocker != null && !blocker.isCompleted) {
      blockConnect = null;
      blocker.completeError(StateError('connect aborted'));
    }
  }

  @override
  Future<void> setMicEnabled(bool enabled) async {
    operations.add(enabled ? 'mic-on' : 'mic-off');
    final body = micBody;
    if (body != null) await body();
    final error = micError;
    if (error != null) throw error;
  }

  @override
  Future<void> setSpeakerOn(bool on) async {
    operations.add(on ? 'speaker:true' : 'speaker:false');
  }

  Object? cameraError;

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    operations.add(enabled ? 'camera-on' : 'camera-off');
    final error = cameraError;
    if (error != null) throw error;
  }

  @override
  Future<void> switchCamera() async {
    operations.add('switch-camera');
  }

  void emit(CallMediaDriverEvent event) {
    if (event is CallMediaParticipantsChanged) participantPushes++;
    _events.add(event);
  }
}
