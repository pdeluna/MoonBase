import 'package:flutter/services.dart';

/// Android ring notifications. Other platforms have no implementation.
class MoonbaseRing {
  MoonbaseRing({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'moonbase_ring';

  final MethodChannel _channel;

  Future<void> show({
    required String baseId,
    required String callId,
    required int expiresAtMs,
    required String title,
    required String body,
    required String callerName,
  }) {
    return _channel.invokeMethod<void>('show', <String, Object>{
      'baseId': baseId,
      'callId': callId,
      'expiresAtMs': expiresAtMs,
      'title': title,
      'body': body,
      'callerName': callerName,
    });
  }

  Future<Map<Object?, Object?>?> current({
    required String baseId,
    required String callId,
  }) async {
    final Object? raw = await _channel.invokeMethod<Object?>(
      'current',
      <String, Object>{'baseId': baseId, 'callId': callId},
    );
    if (raw is Map<Object?, Object?>) return raw;
    if (raw is Map) return Map<Object?, Object?>.from(raw);
    return null;
  }

  Future<void> cancel({
    required String baseId,
    required String callId,
    required int expiresAtMs,
    String? reason,
  }) {
    return _channel.invokeMethod<void>('cancel', <String, Object>{
      'baseId': baseId,
      'callId': callId,
      'expiresAtMs': expiresAtMs,
      if (reason != null) 'reason': reason,
    });
  }

  Future<void> showMissed({
    required String baseId,
    required String callId,
    required String callerName,
  }) {
    return _channel.invokeMethod<void>('showMissed', <String, Object>{
      'baseId': baseId,
      'callId': callId,
      'callerName': callerName,
    });
  }

  Future<Map<Object?, Object?>?> readAndClearPendingAccept() async {
    final Object? raw =
        await _channel.invokeMethod<Object?>('readAndClearPendingAccept');
    if (raw is Map<Object?, Object?>) return raw;
    if (raw is Map) return Map<Object?, Object?>.from(raw);
    return null;
  }

  Future<String?> readAndClearPendingBaseOpen() {
    return _channel.invokeMethod<String>('readAndClearPendingBaseOpen');
  }

  /// Stores the colours the incoming-call screen paints. [mode] is `dark` or
  /// `light`. Colour values are ARGB.
  Future<void> setAppearance({
    required String mode,
    required int background,
    required int primaryText,
    required int secondaryText,
    required int track,
    required int thumb,
    required int accept,
    required int decline,
  }) {
    return _channel.invokeMethod<void>('setAppearance', <String, Object>{
      'mode': mode,
      'background': background,
      'primaryText': primaryText,
      'secondaryText': secondaryText,
      'track': track,
      'thumb': thumb,
      'accept': accept,
      'decline': decline,
    });
  }

  /// Stores whether a locked Accept answers without unlocking.
  Future<void> setAnswerWithoutUnlocking(bool enabled) {
    return _channel.invokeMethod<void>(
      'setAnswerWithoutUnlocking',
      <String, Object>{'enabled': enabled},
    );
  }

  Future<Map<Object?, Object?>?> readLockedCall() async {
    final Object? raw = await _channel.invokeMethod<Object?>('readLockedCall');
    if (raw is Map<Object?, Object?>) return raw;
    if (raw is Map) return Map<Object?, Object?>.from(raw);
    return null;
  }

  Future<void> endLockedCall() {
    return _channel.invokeMethod<void>('endLockedCall');
  }

  Future<void> requestDismissKeyguard() {
    return _channel.invokeMethod<void>('requestDismissKeyguard');
  }

  /// Whether the keyguard is currently locked.
  Future<bool> isDeviceLocked() async {
    final bool? locked = await _channel.invokeMethod<bool>('isDeviceLocked');
    return locked ?? false;
  }

  void setEventHandler({
    required Future<void> Function() onPendingChanged,
    required Future<void> Function(Map<Object?, Object?>? lockedCall)
        onLockedCallChanged,
  }) {
    _channel.setMethodCallHandler((MethodCall call) async {
      switch (call.method) {
        case 'pendingChanged':
          await onPendingChanged();
        case 'lockedCallChanged':
          final Object? args = call.arguments;
          if (args is Map<Object?, Object?>) {
            await onLockedCallChanged(args);
          } else if (args is Map) {
            await onLockedCallChanged(Map<Object?, Object?>.from(args));
          } else {
            await onLockedCallChanged(null);
          }
      }
    });
  }
}
