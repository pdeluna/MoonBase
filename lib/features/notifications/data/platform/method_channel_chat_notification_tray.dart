import 'package:flutter/services.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_tray.dart';

/// Android tray clear via [MainActivity]'s `moonbase/chat_notifications` channel.
class MethodChannelChatNotificationTray implements ChatNotificationTray {
  MethodChannelChatNotificationTray({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('moonbase/chat_notifications');

  final MethodChannel _channel;

  @override
  Future<void> clearBase(String baseId) async {
    final String trimmed = baseId.trim();
    if (trimmed.isEmpty) return;
    await _channel.invokeMethod<void>(
      'clearBase',
      <String, Object>{'baseId': trimmed},
    );
  }
}
