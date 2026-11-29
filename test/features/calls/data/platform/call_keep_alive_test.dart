import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/call_keep_alive.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';

void main() {
  late _Session session;
  late _Service service;

  setUp(() {
    session = _Session();
    service = _Service();
  });

  tearDown(() => session.close());

  CallKeepAlive listen({bool isAndroid = true}) {
    return CallKeepAlive(
      session: session,
      service: service,
      isAndroid: isAndroid,
    );
  }

  test('starts on connected, even when notification permission is denied',
      () async {
    listen();
    session.emit(CallSessionState.connected);
    await pumpEventQueue();

    expect(service.permissionRequests, 1);
    expect(service.permissionGranted, isFalse);
    expect(service.starts, 1);
    expect(service.stops, 0);
  });

  test('stops on idle and ended', () async {
    listen();

    session.emit(CallSessionState.connected);
    await pumpEventQueue();
    session.emit(CallSessionState.idle);
    await pumpEventQueue();

    expect(service.starts, 1);
    expect(service.stops, 1);

    session.emit(CallSessionState.connected);
    await pumpEventQueue();
    session.emit(CallSessionState.ended);
    await pumpEventQueue();

    expect(service.starts, 2);
    expect(service.stops, 2);
    expect(service.permissionRequests, 1);
  });

  test('starts only once across reconnecting then connected', () async {
    listen();

    session.emit(CallSessionState.connected);
    await pumpEventQueue();
    session.emit(CallSessionState.reconnecting);
    await pumpEventQueue();
    session.emit(CallSessionState.connected);
    await pumpEventQueue();

    expect(service.starts, 1);
    expect(service.stops, 0);
  });

  test('a service error does not break the stream', () async {
    final delivered = <CallSessionState>[];
    session.snapshots.listen((snapshot) => delivered.add(snapshot.state));
    service.startError = StateError('service down');
    listen();

    session.emit(CallSessionState.connected);
    await pumpEventQueue();
    service.startError = null;
    session.emit(CallSessionState.connected);
    await pumpEventQueue();

    expect(service.starts, 2);
    expect(
      delivered,
      [CallSessionState.connected, CallSessionState.connected],
    );
  });

  test('iOS does not start or stop the service', () async {
    listen(isAndroid: false);

    session.emit(CallSessionState.connected);
    await pumpEventQueue();
    session.emit(CallSessionState.idle);
    await pumpEventQueue();

    expect(service.permissionRequests, 0);
    expect(service.starts, 0);
    expect(service.stops, 0);
  });
}

class _Service implements CallForegroundService {
  var permissionGranted = false;
  var permissionRequests = 0;
  var starts = 0;
  var stops = 0;
  Object? startError;

  @override
  Future<bool> requestNotificationPermission() async {
    permissionRequests += 1;
    return permissionGranted;
  }

  @override
  Future<void> start() async {
    starts += 1;
    final error = startError;
    if (error != null) throw error;
  }

  @override
  Future<void> stop() async {
    stops += 1;
  }
}

class _Session implements CallMediaSession {
  final _events = StreamController<CallSessionSnapshot>.broadcast(sync: true);

  void emit(CallSessionState state) {
    final busy = state == CallSessionState.connecting ||
        state == CallSessionState.connected ||
        state == CallSessionState.reconnecting;
    _events.add(
      CallSessionSnapshot(
        state: state,
        callId: busy ? const CallId('call-1') : null,
      ),
    );
  }

  Future<void> close() => _events.close();

  @override
  CallSessionSnapshot get current =>
      const CallSessionSnapshot(state: CallSessionState.idle);

  @override
  Stream<CallSessionSnapshot> get snapshots => _events.stream;

  @override
  List<CallParticipant> get currentParticipants => const [];

  @override
  Stream<List<CallParticipant>> get participants =>
      const Stream<List<CallParticipant>>.empty();

  @override
  Future<void> connect(CallTicket ticket) =>
      throw StateError('keep-alive must not call the session');

  @override
  Future<void> leave() =>
      throw StateError('keep-alive must not call the session');

  @override
  Future<void> setMicEnabled(bool enabled) =>
      throw StateError('keep-alive must not call the session');

  @override
  Future<void> setSpeakerOn(bool on) =>
      throw StateError('keep-alive must not call the session');
}
