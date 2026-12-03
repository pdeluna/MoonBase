import 'package:flutter/widgets.dart';

import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/set_camera_enabled.dart';

/// Turns the camera off when the app goes to the background during a call,
/// and back on when it returns, if it was on.
///
/// App-wide (created once in main.dart), because the call continues when the
/// call screen isn't showing. Reacts to [AppLifecycleState.paused] and
/// [AppLifecycleState.resumed] only. `inactive` also fires for the
/// camera-permission dialog and the notification shade, and must not
/// touch the camera.
class CallCameraPauser with WidgetsBindingObserver {
  CallCameraPauser({
    required CallMediaSession session,
    required SetCameraEnabled setCameraEnabled,
  })  : _session = session,
        _setCameraEnabled = setCameraEnabled;

  final CallMediaSession _session;
  final SetCameraEnabled _setCameraEnabled;
  var _resumeCamera = false;
  Future<void> _pending = Future<void>.value();

  /// Completes when every lifecycle change received so far has been handled.
  @visibleForTesting
  Future<void> get idle => _pending;

  void attach() => WidgetsBinding.instance.addObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // One change at a time. A quick Home-and-back would otherwise send
    // "camera on" while "camera off" is still running; LiveKit ignores the
    // unmute (the track isn't muted yet) and the camera ends up off.
    _pending = _pending
        .then((_) => onLifecycle(state))
        .catchError((Object error, StackTrace stack) {
      debugPrint('Camera pause/resume failed: $error\n$stack');
    });
  }

  /// Public for tests.
  Future<void> onLifecycle(AppLifecycleState state) async {
    switch (state) {
      case AppLifecycleState.paused:
        if (!_inCall || !_localCameraOn) return;
        _resumeCamera = true;
        final result = await _setCameraEnabled(
          const SetCameraEnabledParams(enabled: false),
        );
        result.match(
          (failure) => debugPrint('Camera pause failed: ${failure.message}'),
          (_) {},
        );
      case AppLifecycleState.resumed:
        if (!_resumeCamera) return;
        _resumeCamera = false;
        if (!_inCall) return; // the call ended while in the background
        final result = await _setCameraEnabled(
          const SetCameraEnabledParams(enabled: true),
        );
        result.match(
          (failure) => debugPrint('Camera resume failed: ${failure.message}'),
          (_) {},
        );
      default:
        return;
    }
  }

  bool get _inCall =>
      _session.current.state == CallSessionState.connected ||
      _session.current.state == CallSessionState.reconnecting;

  bool get _localCameraOn =>
      _session.currentParticipants.any((p) => p.isLocal && p.isCameraOn);
}
