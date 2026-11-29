import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';

const int _callServiceId = 256;
const String _callNotification = 'MoonBase call in progress';

/// Opens the port and notification channel for the microphone service.
///
/// Call once, after the binding is up and before `runApp`. The task does
/// not repeat and does not restart on boot. Swiping the app away stops it.
void prepareCallForegroundService() {
  FlutterForegroundTask.initCommunicationPort();
  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: 'moonbase_call',
      channelName: 'Calls',
      channelDescription: 'Shown while a call is connected.',
      channelImportance: NotificationChannelImportance.LOW,
      priority: NotificationPriority.LOW,
    ),
    iosNotificationOptions: const IOSNotificationOptions(
      showNotification: false,
    ),
    foregroundTaskOptions: ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.nothing(),
      autoRunOnBoot: false,
      autoRunOnMyPackageReplaced: false,
      allowWakeLock: true,
      allowWifiLock: false,
      allowAutoRestart: false,
      stopWithTask: true,
    ),
  );
}

/// The entry point the foreground service runs in its own isolate.
@pragma('vm:entry-point')
void callKeepAliveCallback() {
  FlutterForegroundTask.setTaskHandler(CallKeepAliveTaskHandler());
}

/// No-op handler. The notification is the whole job; nothing repeats.
class CallKeepAliveTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

/// Android microphone foreground service used while a call is connected.
abstract class CallForegroundService {
  const CallForegroundService();

  /// Asks once. A denial returns false and must not stop the call.
  Future<bool> requestNotificationPermission();

  Future<void> start();

  Future<void> stop();
}

/// [CallForegroundService] over `flutter_foreground_task`.
class FlutterCallForegroundService implements CallForegroundService {
  const FlutterCallForegroundService();

  @override
  Future<bool> requestNotificationPermission() async {
    final current = await FlutterForegroundTask.checkNotificationPermission();
    if (current == NotificationPermission.granted) return true;
    final result = await FlutterForegroundTask.requestNotificationPermission();
    return result == NotificationPermission.granted;
  }

  @override
  Future<void> start() async {
    final result = await FlutterForegroundTask.startService(
      serviceId: _callServiceId,
      serviceTypes: const [ForegroundServiceTypes.microphone],
      notificationTitle: _callNotification,
      notificationText: _callNotification,
      callback: callKeepAliveCallback,
    );
    if (result is ServiceRequestFailure) throw result.error;
  }

  @override
  Future<void> stop() async {
    final result = await FlutterForegroundTask.stopService();
    if (result is ServiceRequestFailure) throw result.error;
  }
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
