import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/join_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/leave_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_camera_enabled.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_muted.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_speaker_on.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/switch_camera.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/watch_live_call.dart';

/// One-shot signal that a call action failed. [seq] makes consecutive
/// failures distinguishable so a `ref.listen` fires for each.
class CallFailureEvent {
  const CallFailureEvent({required this.seq, required this.failure});

  final int seq;
  final Failure failure;

  @override
  bool operator ==(Object other) =>
      other is CallFailureEvent && other.seq == seq;

  @override
  int get hashCode => seq.hashCode;
}

class CallState {
  const CallState({
    this.liveCall = const AsyncValue<LiveCallFeed>.loading(),
    this.session = CallSessionState.idle,
    this.callId,
    this.participants = const [],
    this.isMuted = false,
    this.isSpeakerOn = false,
    this.isJoining = false,
    this.isCameraChanging = false,
    this.lastFailure,
    this.connectedSince,
  });

  final AsyncValue<LiveCallFeed> liveCall;
  final CallSessionState session;

  /// The media session's call id while this scope owns a connecting,
  /// connected, or reconnecting session.
  final CallId? callId;
  final List<CallParticipant> participants;
  final bool isMuted;
  final bool isSpeakerOn;

  /// True from the start of [CallController.join] until the use case
  /// returns, on both success and failure.
  final bool isJoining;

  /// True while [CallController.toggleCamera] is waiting on the use case.
  final bool isCameraChanging;
  final CallFailureEvent? lastFailure;

  /// When this scope's session first became [CallSessionState.connected]
  /// for the current call. Cleared when the session goes idle.
  final DateTime? connectedSince;

  /// Read from the local participant the session publishes, so it can't
  /// drift from what the room really sends.
  bool get isCameraOn => participants.any((p) => p.isLocal && p.isCameraOn);

  CallState copyWith({
    AsyncValue<LiveCallFeed>? liveCall,
    CallSessionState? session,
    Object? callId = _keepCallId,
    List<CallParticipant>? participants,
    bool? isMuted,
    bool? isSpeakerOn,
    bool? isJoining,
    bool? isCameraChanging,
    CallFailureEvent? lastFailure,
    Object? connectedSince = _keepConnectedSince,
  }) {
    return CallState(
      liveCall: liveCall ?? this.liveCall,
      session: session ?? this.session,
      callId: identical(callId, _keepCallId) ? this.callId : callId as CallId?,
      participants: participants ?? this.participants,
      isMuted: isMuted ?? this.isMuted,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
      isJoining: isJoining ?? this.isJoining,
      isCameraChanging: isCameraChanging ?? this.isCameraChanging,
      lastFailure: lastFailure ?? this.lastFailure,
      connectedSince: identical(connectedSince, _keepConnectedSince)
          ? this.connectedSince
          : connectedSince as DateTime?,
    );
  }
}

const _keepCallId = Object();
const _keepConnectedSince = Object();

/// One scope's live call and this device's media session.
///
/// Reads [CallMediaSession.current] at construction, then follows
/// [CallMediaSession.snapshots]. The session counts as this scope's when
/// any of these hold: this controller's [join] is in flight (it started
/// from idle, so the call it connects is this one); the snapshot's call id
/// is the ticket from the last successful [join]; or that id is the live
/// call id from the feed. Otherwise the state shows idle and no
/// participants. The remembered ticket is cleared when the session goes
/// idle or ended, and [CallState.isMuted] and [CallState.isSpeakerOn]
/// return to false. [CallState.isJoining] is true from the start of [join]
/// until the use case returns, and it is cleared before that result's
/// snapshot is read again. [CallBusyFailure] is raised only when [join]
/// finds a busy session that matches none of those.
///
/// [dispose] cancels the feed and session subscriptions. It does not leave
/// the call.
class CallController extends StateNotifier<CallState> {
  CallController({
    required CallScope scope,
    required WatchLiveCall watchLiveCall,
    required JoinCall joinCall,
    required LeaveCall leaveCall,
    required SetMuted setMuted,
    required SetSpeakerOn setSpeakerOn,
    required SetCameraEnabled setCameraEnabled,
    required SwitchCamera switchCamera,
    required CallMediaSession media,
  })  : _scope = scope,
        _watchLiveCall = watchLiveCall,
        _joinCall = joinCall,
        _leaveCall = leaveCall,
        _setMuted = setMuted,
        _setSpeakerOn = setSpeakerOn,
        _setCameraEnabled = setCameraEnabled,
        _switchCamera = switchCamera,
        _media = media,
        super(const CallState()) {
    _feedSub = _watchLiveCall(_scope).listen(_onFeed, onError: _onFeedError);
    _applySnapshot(_media.current, _media.currentParticipants);
    _snapshotSub = _media.snapshots.listen(_onSnapshot);
    _participantSub = _media.participants.listen(_onParticipants);
  }

  final CallScope _scope;
  final WatchLiveCall _watchLiveCall;
  final JoinCall _joinCall;
  final LeaveCall _leaveCall;
  final SetMuted _setMuted;
  final SetSpeakerOn _setSpeakerOn;
  final SetCameraEnabled _setCameraEnabled;
  final SwitchCamera _switchCamera;
  final CallMediaSession _media;

  StreamSubscription<LiveCallFeed>? _feedSub;
  StreamSubscription<CallSessionSnapshot>? _snapshotSub;
  StreamSubscription<List<CallParticipant>>? _participantSub;

  CallId? _liveCallId;
  CallId? _joinedCallId;
  CallId? _connectedCallId;
  var _joinInFlight = false;
  var _failureSeq = 0;

  @override
  void dispose() {
    _feedSub?.cancel();
    _snapshotSub?.cancel();
    _participantSub?.cancel();
    super.dispose();
  }

  /// [callId] joins that call. Without one, join starts or rejoins the
  /// scope's live call.
  ///
  /// Ignored when a join is already in flight, or when this scope is already
  /// in a call. A busy session for some other call emits [CallBusyFailure]
  /// and does not call the use case.
  Future<void> join({CallId? callId}) async {
    if (_joinInFlight) return;
    final snapshot = _media.current;
    if (_isBusy(snapshot) && !_owns(snapshot)) {
      _fail(const CallBusyFailure());
      return;
    }
    if (_isBusy(snapshot)) return;
    _joinInFlight = true;
    state = state.copyWith(isJoining: true);
    final result = await _joinCall(
      JoinCallParams(scope: _scope, callId: callId),
    );
    if (!mounted) return;
    switch (result) {
      case Left(:final value):
        _joinInFlight = false;
        // Cleared before the snapshot is read. A failed join still shows
        // idle when that snapshot is busy, so the call screen can pop.
        state = state.copyWith(isJoining: false);
        final snapshot = _media.current;
        final participants = _media.currentParticipants;
        _showIdle(resetControls: state.session != CallSessionState.idle);
        if (snapshot.state == CallSessionState.idle ||
            snapshot.state == CallSessionState.ended) {
          _applySnapshot(snapshot, participants);
        }
        _fail(value);
      case Right(:final value):
        _joinedCallId = CallId(value.callId);
        _joinInFlight = false;
        state = state.copyWith(isJoining: false);
        _applySnapshot(_media.current, _media.currentParticipants);
    }
  }

  Future<void> leave() async {
    final result = await _leaveCall(const NoParams());
    if (!mounted) return;
    result.match((failure) => _fail(failure), (_) {});
  }

  Future<void> toggleMute() async {
    final muted = !state.isMuted;
    final result = await _setMuted(SetMutedParams(muted: muted));
    if (!mounted) return;
    result.match(
      _fail,
      (_) => state = state.copyWith(isMuted: muted),
    );
  }

  Future<void> toggleSpeaker() async {
    final on = !state.isSpeakerOn;
    final result = await _setSpeakerOn(SetSpeakerOnParams(on: on));
    if (!mounted) return;
    result.match(
      _fail,
      (_) => state = state.copyWith(isSpeakerOn: on),
    );
  }

  Future<void> toggleCamera() async {
    if (state.isCameraChanging) return;
    final enable = !state.isCameraOn;
    state = state.copyWith(isCameraChanging: true);
    final result = await _setCameraEnabled(
      SetCameraEnabledParams(enabled: enable),
    );
    if (!mounted) return;
    state = state.copyWith(isCameraChanging: false);
    // No local camera flag to set: the session republishes participants
    // after the change, and isCameraOn reads from them.
    result.match(_fail, (_) {});
  }

  Future<void> switchCamera() async {
    final result = await _switchCamera(const NoParams());
    if (!mounted) return;
    result.match(_fail, (_) {});
  }

  void _onFeed(LiveCallFeed feed) {
    if (!mounted) return;
    _liveCallId = feed.call?.id;
    state = state.copyWith(liveCall: AsyncValue.data(feed));
    _applySnapshot(_media.current, _media.currentParticipants);
  }

  void _onFeedError(Object error, StackTrace stackTrace) {
    debugPrint('Call feed error for $_scope: $error');
    if (!mounted) return;
    state = state.copyWith(liveCall: AsyncValue.error(error, stackTrace));
  }

  void _onSnapshot(CallSessionSnapshot snapshot) {
    if (!mounted) return;
    _applySnapshot(snapshot, _media.currentParticipants);
  }

  void _onParticipants(List<CallParticipant> participants) {
    if (!mounted) return;
    _applySnapshot(_media.current, participants);
  }

  /// True when [snapshot] is this controller's call. See the class comment.
  bool _owns(CallSessionSnapshot snapshot) {
    if (_joinInFlight) return true;
    final callId = snapshot.callId;
    if (callId == null) return false;
    return callId == _joinedCallId || callId == _liveCallId;
  }

  bool _isBusy(CallSessionSnapshot snapshot) {
    return snapshot.state == CallSessionState.connecting ||
        snapshot.state == CallSessionState.connected ||
        snapshot.state == CallSessionState.reconnecting;
  }

  void _applySnapshot(
    CallSessionSnapshot snapshot,
    List<CallParticipant> participants,
  ) {
    final ending = snapshot.state == CallSessionState.idle ||
        snapshot.state == CallSessionState.ended;
    if (ending) _joinedCallId = null;
    if (!mounted) return;
    if (ending || !_owns(snapshot)) {
      if (state.session == CallSessionState.idle &&
          state.callId == null &&
          state.participants.isEmpty &&
          !state.isMuted &&
          !state.isSpeakerOn &&
          !state.isCameraChanging &&
          state.connectedSince == null) {
        return;
      }
      // Only a session this controller was showing resets the toggles.
      // An idle controller stays as the user left it.
      _showIdle(resetControls: state.session != CallSessionState.idle);
      return;
    }
    DateTime? connectedSince = state.connectedSince;
    if (snapshot.state == CallSessionState.connected) {
      if (connectedSince == null || snapshot.callId != _connectedCallId) {
        connectedSince = DateTime.now();
        _connectedCallId = snapshot.callId;
      }
    }
    state = state.copyWith(
      session: snapshot.state,
      callId: snapshot.callId,
      participants: List<CallParticipant>.unmodifiable(participants),
      connectedSince: connectedSince,
    );
  }

  void _showIdle({required bool resetControls}) {
    _connectedCallId = null;
    state = state.copyWith(
      session: CallSessionState.idle,
      callId: null,
      participants: const [],
      isMuted: resetControls ? false : state.isMuted,
      isSpeakerOn: resetControls ? false : state.isSpeakerOn,
      isCameraChanging: false,
      connectedSince: null,
    );
  }

  void _fail(Failure failure) {
    if (!mounted) return;
    state = state.copyWith(
      lastFailure: CallFailureEvent(seq: ++_failureSeq, failure: failure),
    );
  }
}
