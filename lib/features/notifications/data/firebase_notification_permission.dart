import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/features/notifications/data/notification_prefs.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/notification_permission.dart';

class FirebaseNotificationPermission implements NotificationPermission {
  FirebaseNotificationPermission({
    FirebaseMessaging? messaging,
    required SharedPreferences prefs,
  })  : _messaging = messaging ?? FirebaseMessaging.instance,
        _prefs = prefs;

  final FirebaseMessaging _messaging;
  final SharedPreferences _prefs;

  @override
  Future<bool> isGranted() async {
    final settings = await _messaging.getNotificationSettings();
    final status = settings.authorizationStatus;
    return status == AuthorizationStatus.authorized ||
        status == AuthorizationStatus.provisional;
  }

  @override
  Future<bool> isNotDetermined() async {
    final settings = await _messaging.getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.notDetermined;
  }

  @override
  Future<bool> wasAsked() async =>
      _prefs.getBool(notificationPermissionAskedKey) ?? false;

  @override
  Future<void> request() => _messaging.requestPermission();

  @override
  Future<void> markAsked() =>
      _prefs.setBool(notificationPermissionAskedKey, true);
}
