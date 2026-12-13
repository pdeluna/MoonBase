import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/features/notifications/data/firebase_notification_permission.dart';
import 'package:moonbase_skeleton/features/notifications/data/notification_prefs.dart';

class _Messaging extends Mock implements FirebaseMessaging {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the asked flag ignores the old Not now key', () async {
    SharedPreferences.setMockInitialValues({
      'notifications.permissionAsked': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final permission = FirebaseNotificationPermission(
      messaging: _Messaging(),
      prefs: prefs,
    );

    expect(await permission.wasAsked(), isFalse);

    await permission.markAsked();

    expect(prefs.getBool(notificationPermissionAskedKey), isTrue);
    expect(prefs.getBool('notifications.permissionAsked'), isTrue);
    expect(await permission.wasAsked(), isTrue);
  });
}
