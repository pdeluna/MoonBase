/// The system notification permission.
///
/// iOS decides whether to ask from [isNotDetermined] (the OS status).
/// Android 13+ uses [wasAsked] / [markAsked], a once-per-install flag.
abstract class NotificationPermission {
  const NotificationPermission();

  Future<bool> isGranted();

  /// True while the OS has never resolved this permission.
  /// iOS: `AuthorizationStatus.notDetermined`.
  Future<bool> isNotDetermined();

  Future<bool> wasAsked();

  Future<void> request();

  Future<void> markAsked();
}
