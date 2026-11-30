import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';

/// Android microphone foreground service used while a call is connected.
abstract class CallForegroundService {
  const CallForegroundService();

  /// Asks once. A denial returns false and must not stop the call.
  Future<bool> requestNotificationPermission();

  Future<void> start();

  Future<void> stop();
}

/// Starts the microphone service when the session connects and stops it
/// when the session goes idle or ended.
///
/// Android only. The snapshot stream is synchronous, so this never calls
/// back into the session and never calls the service from the listener.
/// A service error is printed and does not end the subscription. The
/// session retains that subscription for the process lifetime.
class CallKeepAlive {
  CallKeepAlive({
    required CallMediaSession session,
    required CallForegroundService service,
    bool? isAndroid,
  })  : _service = service,
        _isAndroid =
            isAndroid ?? defaultTargetPlatform == TargetPlatform.android {
    session.snapshots.listen(_enqueue);
  }

  final CallForegroundService _service;
  final bool _isAndroid;

  Future<void> _tail = Future<void>.value();
  var _running = false;
  var _askedNotificationPermission = false;

  void _enqueue(CallSessionSnapshot snapshot) {
    _tail = _tail.then((_) => _apply(snapshot));
  }

  Future<void> _apply(CallSessionSnapshot snapshot) async {
    // Leave the synchronous broadcast delivery before touching the service.
    await Future<void>.value();
    try {
      if (snapshot.state == CallSessionState.connected) {
        if (_running || !_isAndroid) return;
        if (!_askedNotificationPermission) {
          _askedNotificationPermission = true;
          await _service.requestNotificationPermission();
        }
        await _service.start();
        _running = true;
      } else if (snapshot.state == CallSessionState.idle ||
          snapshot.state == CallSessionState.ended) {
        if (!_running) return;
        await _service.stop();
        _running = false;
      }
    } catch (error, stackTrace) {
      debugPrint('Call keep-alive failed: $error\n$stackTrace');
    }
  }
}
