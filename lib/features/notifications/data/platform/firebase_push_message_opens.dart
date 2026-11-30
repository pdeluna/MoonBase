import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/opened_push_message.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/push_message_opens.dart';

class FirebasePushMessageOpens implements PushMessageOpens {
  FirebasePushMessageOpens({FirebaseMessaging? messaging})
      : _messaging = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _messaging;

  @override
  Future<OpenedPushMessage?> getInitialMessage() async {
    final RemoteMessage? message = await _messaging.getInitialMessage();
    if (message == null) return null;
    return _opened(message);
  }

  @override
  Stream<OpenedPushMessage> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp.map(_opened);

  static OpenedPushMessage _opened(RemoteMessage message) {
    final Map<String, String> data = <String, String>{};
    for (final MapEntry<String, dynamic> entry in message.data.entries) {
      final Object? value = entry.value;
      if (value is String) data[entry.key] = value;
    }
    return OpenedPushMessage(data: data);
  }
}
