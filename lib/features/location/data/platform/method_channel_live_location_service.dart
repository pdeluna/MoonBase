import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/live_location_foreground_service.dart';

const String liveLocationChannelName = 'moonbase/live_location';

/// [LiveLocationForegroundService] over the app-owned Android service.
///
/// iOS does nothing: background updates come from the location stream, and
/// there is no local notification for a self-stop.
class MethodChannelLiveLocationService
    implements LiveLocationForegroundService {
  MethodChannelLiveLocationService({
    MethodChannel? channel,
    bool? isAndroid,
    void Function()? onOpenLocation,
  })  : _channel = channel ?? const MethodChannel(liveLocationChannelName),
        _isAndroid =
            isAndroid ?? defaultTargetPlatform == TargetPlatform.android,
        _onOpenLocation = onOpenLocation;

  final MethodChannel _channel;
  final bool _isAndroid;
  final void Function()? _onOpenLocation;
  void Function()? _onStartFailed;

  @override
  Future<void> start({required String title, required String body}) async {
    if (!_isAndroid) return;
    final result = await guard<void>(
      () => _channel.invokeMethod<void>('start', <String, String>{
        'title': title,
        'body': body,
      }),
    );
    if (result.isLeft) _onStartFailed?.call();
  }

  @override
  Future<void> stop() {
    if (!_isAndroid) return Future<void>.value();
    return _channel.invokeMethod<void>('stop');
  }

  @override
  Future<void> showStopped({required String title, required String body}) {
    if (!_isAndroid) return Future<void>.value();
    return _channel.invokeMethod<void>('stopped', <String, String>{
      'title': title,
      'body': body,
    });
  }

  @override
  void listenForStop(
    void Function() onStop, {
    void Function()? onStartFailed,
    void Function()? onNotificationsBlocked,
  }) {
    _onStartFailed = onStartFailed;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'notificationStop':
          onStop();
        case 'openLocation':
          _onOpenLocation?.call();
        case 'startFailed':
          onStartFailed?.call();
        case 'notificationsBlocked':
          onNotificationsBlocked?.call();
      }
    });
    if (!_isAndroid || _onOpenLocation == null) return;
    unawaited(_consumeOpenLocation());
  }

  /// A tap that launched the process arrives before this handler exists.
  Future<void> _consumeOpenLocation() async {
    final open = await _channel.invokeMethod<bool>('consumeOpenLocation');
    if (open == true) _onOpenLocation?.call();
  }
}
