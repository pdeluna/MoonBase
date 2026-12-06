import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Compile-time proof that FLN 22.3.3 exposes the chat-notification APIs.
///
/// Not called at runtime. [LocalChatNotificationPresenter] is the real use;
/// this file exists so `fvm flutter analyze` fails if a pin drops an API.
@pragma('vm:entry-point')
void flnBackgroundNotificationResponse(NotificationResponse response) {}

Future<void> flnApiCompileCheck(FlutterLocalNotificationsPlugin plugin) async {
  await plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
    onDidReceiveBackgroundNotificationResponse:
        flnBackgroundNotificationResponse,
  );
  await plugin.getNotificationAppLaunchDetails();

  final AndroidFlutterLocalNotificationsPlugin? android = plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  await android?.getActiveNotificationMessagingStyle(id: 0, tag: 'baseId');

  const AndroidNotificationAction reply = AndroidNotificationAction(
    'CHAT_REPLY',
    'Reply',
    inputs: <AndroidNotificationActionInput>[
      AndroidNotificationActionInput(label: 'Reply'),
    ],
    cancelNotification: false,
    showsUserInterface: false,
  );

  await plugin.show(
    id: 0,
    title: null,
    body: null,
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'chat_messages_v1',
        'Chat messages',
        tag: 'baseId',
        actions: <AndroidNotificationAction>[reply],
      ),
    ),
  );
  await plugin.cancel(id: 0, tag: 'baseId');
}
