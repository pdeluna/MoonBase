import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/method_channel_chat_notification_tray.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/noop_chat_notification_tray.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_tray.dart';

ChatNotificationTray chatNotificationTrayForPlatform() {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return MethodChannelChatNotificationTray();
  }
  return const NoopChatNotificationTray();
}
