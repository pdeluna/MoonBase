import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// iOS UserDefaults / category registration for quick reply (Part 5).
///
/// No-op off iOS until the AppDelegate channel exists.
class ChatReplyBridge {
  ChatReplyBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('moonbase/chat_reply');

  final MethodChannel _channel;

  Future<void> setReplyWithoutUnlocking(bool enabled) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    await _channel.invokeMethod<void>(
      'setReplyWithoutUnlocking',
      <String, Object>{'enabled': enabled},
    );
  }
}
