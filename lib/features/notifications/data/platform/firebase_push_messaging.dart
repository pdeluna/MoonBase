import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/push_messaging.dart';

class FirebasePushMessaging implements PushMessaging {
  FirebasePushMessaging({FirebaseMessaging? messaging, bool? apple})
      : _messaging = messaging ?? FirebaseMessaging.instance,
        _apple = apple ??
            (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  final FirebaseMessaging _messaging;
  final bool _apple;

  @override
  Future<void> setAutoInitEnabled(bool enabled) =>
      _messaging.setAutoInitEnabled(enabled);

  /// On iOS, FCM can only issue a token after APNs has given the device its
  /// token, which can take a few seconds after launch. Wait for it first.
  @override
  Future<String?> getToken() async {
    if (_apple) {
      final String? apns = await waitForApnsToken(_messaging.getAPNSToken);
      if (apns == null) throw StateError('apns token unavailable');
    }
    return _messaging.getToken();
  }

  @override
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;
}

/// Calls [read] until it returns a token, up to [attempts] times.
/// Returns null if it never does. 20 x 500 ms = 10 s by default.
Future<String?> waitForApnsToken(
  Future<String?> Function() read, {
  Duration interval = const Duration(milliseconds: 500),
  int attempts = 20,
}) async {
  for (var i = 0; i < attempts; i++) {
    final String? token = await read();
    if (token != null && token.isNotEmpty) return token;
    if (i < attempts - 1) await Future<void>.delayed(interval);
  }
  return null;
}