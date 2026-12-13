import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/live_location_foreground_service.dart';

const String liveLocationChannelName = 'moonbase/live_location';

/// [LiveLocationForegroundService] over the app-owned Android service.
///
/// iOS does nothing: background updates come from the location stream.
class MethodChannelLiveLocationService implements LiveLocationForegroundService {
  MethodChannelLiveLocationService({
    MethodChannel? channel,
    bool? isAndroid,
  })  : _channel = channel ?? const MethodChannel(liveLocationChannelName),
        _isAndroid =
            isAndroid ?? defaultTargetPlatform == TargetPlatform.android;

  final MethodChannel _channel;
  final bool _isAndroid;

  @override
  Future<void> start({required String text}) {
    if (!_isAndroid) return Future<void>.value();
    return _channel.invokeMethod<void>('start', <String, String>{'text': text});
  }

  @override
  Future<void> stop() {
    if (!_isAndroid) return Future<void>.value();
    return _channel.invokeMethod<void>('stop');
  }

  @override
  void listenForStop(void Function() onStop) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'notificationStop') onStop();
    });
  }
}
