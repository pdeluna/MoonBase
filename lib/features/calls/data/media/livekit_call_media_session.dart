import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/media/call_media_driver.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';

/// Time limits for each connect step, so a stuck SDK call becomes a
/// [CallConnectFailure] the user can retry, instead of "Connecting…" until
/// the app is killed.
///
/// The connect limit includes the driver's wait for the previous room
/// (up to 8 s). The mic limit leaves time for the first-call permission
/// dialog.
const Duration kCallConnectTimeout = Duration(seconds: 30);
const Duration kCallMicTimeout = Duration(seconds: 60);
const Duration kCallSpeakerTimeout = Duration(seconds: 10);

/// [CallMediaSession] over a [CallMediaDriver].
///
/// The driver is the only place that knows about the call SDK.
class LiveKitCallMediaSession implements CallMediaSession {
  LiveKitCallMediaSession({
    required CallMediaDriver driver,
    Duration connectTimeout = kCallConnectTimeout,
    Duration micTimeout = kCallMicTimeout,
    Duration speakerTimeout = kCallSpeakerTimeout,
  })  : _driver = driver,
        _connectTimeout = connectTimeout,
        _micTimeout = micTimeout,
        _speakerTimeout = speakerTimeout {
    // Held by the driver's stream for this session's life.
    _driver.events.listen(_onDriverEvent);
  }

  final CallMediaDriver _driver;
  final Duration _connectTimeout;
  final Duration _micTimeout;
  final Duration _speakerTimeout;

  // Sync so [current] is assigned before a listener runs. A listener must
  // not call back into this session synchronously: adding to a sync
  // broadcast controller while it is delivering throws.
  final _snapshots = StreamController<CallSessionSnapshot>.broadcast(
    sync: true,
  );
  final _participantEvents = StreamController<List<CallParticipant>>.broadcast(
    sync: true,
  );

  CallSessionSnapshot _current =
      const CallSessionSnapshot(state: CallSessionState.idle);
  List<CallParticipant> _participants = const [];
  var _generation = 0;
  var _watchSetupDisconnect = false;
  var _setupDisconnected = false;

  @override
  CallSessionSnapshot get current => _current;

  @override
  Stream<CallSessionSnapshot> get snapshots => _snapshots.stream;

  @override
  List<CallParticipant> get currentParticipants => _participants;

  @override
  Stream<List<CallParticipant>> get participants => _participantEvents.stream;

  @override
  Future<void> connect(CallTicket ticket) async {
    final callId = CallId(ticket.callId);
    final generation = ++_generation;
    _setupDisconnected = false;
    _watchSetupDisconnect = false;
    _emit(CallSessionSnapshot(
      state: CallSessionState.connecting,
      callId: callId,
    ));
    try {
      await _driver
          .connect(url: ticket.url, token: ticket.token)
          .timeout(_connectTimeout);
      _ensureCurrent(generation);
      _watchSetupDisconnect = true;
      await _driver.setMicEnabled(true).timeout(_micTimeout);
      _ensureCurrent(generation);
      await _driver.setSpeakerOn(false).timeout(_speakerTimeout);
      _ensureCurrent(generation);
      _watchSetupDisconnect = false;
      _setParticipants(_driver.participants);
      _emit(CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: callId,
      ));
    } on _ConnectSuperseded {
      _watchSetupDisconnect = false;
      await _driver.disconnect();
    } catch (error, stack) {
      _watchSetupDisconnect = false;
      _setupDisconnected = false;
      await _driver.disconnect();
      if (generation != _generation) return;
      _emitIdle();
      _logConnectFailure(error, stack, ticket.token);
      if (error is MicrophoneAccessDeniedException) {
        throw const MicrophonePermissionFailure();
      }
      throw const CallConnectFailure();
    }
  }

  @override
  Future<void> setMicEnabled(bool enabled) {
    _requireInCall();
    return _driver.setMicEnabled(enabled);
  }

  @override
  Future<void> setSpeakerOn(bool on) {
    _requireInCall();
    return _driver.setSpeakerOn(on);
  }

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    _requireInCall();
    try {
      await _driver.setCameraEnabled(enabled);
    } on CameraAccessDeniedException {
      throw const CameraPermissionFailure();
    }
  }

  @override
  Future<void> switchCamera() {
    _requireInCall();
    return _driver.switchCamera();
  }

  @override
  Future<void> leave() async {
    if (_current.state == CallSessionState.idle ||
        _current.state == CallSessionState.ended) {
      return;
    }
    _generation++;
    _watchSetupDisconnect = false;
    _emitEnded();
    await _driver.disconnect();
  }

  void _ensureCurrent(int generation) {
    if (generation != _generation) throw const _ConnectSuperseded();
    if (_setupDisconnected) throw const _SetupLost();
  }

  void _requireInCall() {
    if (_current.state != CallSessionState.connected &&
        _current.state != CallSessionState.reconnecting) {
      throw const CallEndedFailure();
    }
  }

  void _onDriverEvent(CallMediaDriverEvent event) {
    switch (event) {
      case CallMediaReconnecting():
        _onReconnecting();
      case CallMediaReconnected():
        _onReconnected();
      case CallMediaDisconnected():
        _onDisconnected();
      case CallMediaParticipantsChanged():
        _onParticipants();
    }
  }

  void _onReconnecting() {
    if (!_inCall) return;
    _emit(CallSessionSnapshot(
      state: CallSessionState.reconnecting,
      callId: _current.callId,
    ));
  }

  void _onReconnected() {
    if (!_inCall) return;
    _emit(CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: _current.callId,
    ));
  }

  void _onDisconnected() {
    if (_current.state == CallSessionState.connecting &&
        _watchSetupDisconnect) {
      _setupDisconnected = true;
      return;
    }
    if (!_inCall) return;
    _generation++;
    _emitEnded();
    unawaited(_driver.disconnect());
  }

  void _onParticipants() {
    if (!_inCall) return;
    _setParticipants(_driver.participants);
  }

  bool get _inCall =>
      _current.state == CallSessionState.connected ||
      _current.state == CallSessionState.reconnecting;

  void _emitIdle() {
    _clearParticipants();
    _emit(const CallSessionSnapshot(state: CallSessionState.idle));
  }

  void _emitEnded() {
    _clearParticipants();
    _emit(const CallSessionSnapshot(state: CallSessionState.ended));
  }

  void _emit(CallSessionSnapshot next) {
    _current = next;
    _snapshots.add(next);
  }

  void _setParticipants(List<CallMediaDriverParticipant> source) {
    _participants = List<CallParticipant>.unmodifiable([
      for (final participant in source)
        if (participant.identity.isNotEmpty)
          CallParticipant(
            userId: UserId(participant.identity),
            displayName: participant.name,
            isLocal: participant.isLocal,
            isSpeaking: participant.isSpeaking,
            isMuted: participant.isMuted,
            isCameraOn: participant.isCameraOn,
            isScreenSharing: participant.isScreenSharing,
          ),
    ]);
    _participantEvents.add(_participants);
  }

  void _clearParticipants() {
    _participants = const [];
    _participantEvents.add(const []);
  }

  void _logConnectFailure(Object error, StackTrace stack, String token) {
    var text = '$error\n$stack';
    if (token.isNotEmpty) {
      text = text.replaceAll(token, '[redacted]');
    }
    debugPrint('Call connect failed: $text');
  }
}

/// [leave] won the race with [LiveKitCallMediaSession.connect].
class _ConnectSuperseded {
  const _ConnectSuperseded();
}

/// The room died after connect returned and before the session was up.
class _SetupLost {
  const _SetupLost();

  @override
  String toString() => 'Room disconnected before the call was connected';
}
