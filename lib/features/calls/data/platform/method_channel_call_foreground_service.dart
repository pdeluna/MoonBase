import 'package:flutter/services.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/call_keep_alive.dart';

const String _channelName = 'moonbase/call_keep_alive';

/// [CallForegroundService] over the app-owned Android service.
class MethodChannelCallForegroundService implements CallForegroundService {
  const MethodChannelCallForegroundService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(_channelName);

  final MethodChannel _channel;

  @override
  Future<bool> requestNotificationPermission() async {
    final granted =
        await _channel.invokeMethod<bool>('requestNotificationPermission');
    return granted ?? false;
  }

  @override
  Future<void> start() {
    return _channel.invokeMethod<void>('start');
  }

  @override
  Future<void> stop() {
    return _channel.invokeMethod<void>('stop');
  }
}
