/// The system notification permission, plus the once-per-install flag.
abstract class NotificationPermission {
  const NotificationPermission();

  Future<bool> isGranted();

  Future<bool> wasAsked();

  Future<void> request();

  Future<void> markAsked();
}
