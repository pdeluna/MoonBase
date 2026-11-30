/// FCM calls. May throw. Callers wrap them in `guard`.
abstract class PushMessaging {
  const PushMessaging();

  Future<void> setAutoInitEnabled(bool enabled);

  Future<String?> getToken();

  Future<void> deleteToken();

  Stream<String> get onTokenRefresh;
}
