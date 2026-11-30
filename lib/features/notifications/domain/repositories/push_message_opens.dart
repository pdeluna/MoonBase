import 'package:moonbase_skeleton/features/notifications/domain/entities/opened_push_message.dart';

/// Notification taps. Does not subscribe to foreground display.
abstract class PushMessageOpens {
  /// The message that cold-started the app, or null.
  Future<OpenedPushMessage?> getInitialMessage();

  /// Taps that bring the app forward from the background.
  Stream<OpenedPushMessage> get onMessageOpenedApp;
}
