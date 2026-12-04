import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_camera_enabled.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_camera_pauser.dart';

void main() {
  late _Session session;
  late CallCameraPauser pauser;

  setUp(() {
    session = _Session();
    pauser = CallCameraPauser(
      session: session,
      setCameraEnabled: SetCameraEnabled(session),
    );
  });

  test('paused with camera on turns it off; resumed turns it back on',
      () async {
    session.connectWithCamera();

    await pauser.onLifecycle(AppLifecycleState.paused);
    expect(session.cameraCalls, [false]);

    await pauser.onLifecycle(AppLifecycleState.resumed);
    expect(session.cameraCalls, [false, true]);
  });

  test('paused with camera off does nothing on pause or resume', () async {
    session.connectWithoutCamera();

    await pauser.onLifecycle(AppLifecycleState.paused);
    await pauser.onLifecycle(AppLifecycleState.resumed);

    expect(session.cameraCalls, isEmpty);
  });

  test('inactive and hidden do not touch the camera', () async {
    session.connectWithCamera();

    await pauser.onLifecycle(AppLifecycleState.inactive);
    await pauser.onLifecycle(AppLifecycleState.hidden);

    expect(session.cameraCalls, isEmpty);
  });

  test('resumed after the call ends does not re-enable the camera', () async {
    session.connectWithCamera();
    await pauser.onLifecycle(AppLifecycleState.paused);
    expect(session.cameraCalls, [false]);

    session.goIdle();
    await pauser.onLifecycle(AppLifecycleState.resumed);

    expect(session.cameraCalls, [false]);
  });

  test('a CameraPermissionFailure on resume does not throw', () async {
    session.connectWithCamera();
    await pauser.onLifecycle(AppLifecycleState.paused);
    session.cameraError = const CameraPermissionFailure();

    await expectLater(
      pauser.onLifecycle(AppLifecycleState.resumed),
      completes,
    );
  });

  test('a quick pause and resume run in order', () async {
    session.connectWithCamera();
    final blocker = Completer<void>();
    session.blockCamera = blocker;

    pauser.didChangeAppLifecycleState(AppLifecycleState.paused);
    pauser.didChangeAppLifecycleState(AppLifecycleState.resumed);

    await Future<void>.delayed(Duration.zero);
    expect(session.cameraStarts, [false]);

    blocker.complete();
    await pauser.idle;

    expect(session.cameraStarts, [false, true]);
    expect(session.cameraCalls, [false, true]);
  });
}

class _Session implements CallMediaSession {
  CallSessionSnapshot _current =
      const CallSessionSnapshot(state: CallSessionState.idle);
  List<CallParticipant> _people = const [];
  final cameraCalls = <bool>[];
  final cameraStarts = <bool>[];
  Completer<void>? blockCamera;
  Object? cameraError;

  void connectWithCamera() {
    _current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('call-1'),
    );
    _people = const [
      CallParticipant(
        userId: UserId('alice'),
        displayName: 'Ada',
        isLocal: true,
        isSpeaking: false,
        isMuted: false,
        isCameraOn: true,
      ),
    ];
  }

  void connectWithoutCamera() {
    _current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('call-1'),
    );
    _people = const [
      CallParticipant(
        userId: UserId('alice'),
        displayName: 'Ada',
        isLocal: true,
        isSpeaking: false,
        isMuted: false,
      ),
    ];
  }

  void goIdle() {
    _current = const CallSessionSnapshot(state: CallSessionState.idle);
    _people = const [];
  }

  @override
  CallSessionSnapshot get current => _current;

  @override
  List<CallParticipant> get currentParticipants => _people;

  @override
  Stream<CallSessionSnapshot> get snapshots => const Stream.empty();

  @override
  Stream<List<CallParticipant>> get participants => const Stream.empty();

  @override
  Future<void> connect(CallTicket ticket) async {}

  @override
  Future<void> leave() async {}

  @override
  Future<void> setMicEnabled(bool enabled) async {}

  @override
  Future<void> setSpeakerOn(bool on) async {}

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    cameraStarts.add(enabled);
    final blocker = blockCamera;
    if (blocker != null) {
      blockCamera = null;
      await blocker.future;
    }
    final error = cameraError;
    if (error != null) throw error;
    cameraCalls.add(enabled);
  }

  @override
  Future<void> switchCamera() async {}
}
