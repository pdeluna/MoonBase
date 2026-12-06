import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_tray.dart';

/// No-op off Android. iOS clears via the system when the user opens the thread.
class NoopChatNotificationTray implements ChatNotificationTray {
  const NoopChatNotificationTray();

  @override
  Future<void> clearBase(String baseId) async {}
}
