/// Clears system-drawn chat notifications for one base.
abstract class ChatNotificationTray {
  Future<void> clearBase(String baseId);
}
