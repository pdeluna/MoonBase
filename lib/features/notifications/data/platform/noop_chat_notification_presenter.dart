import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_presenter.dart';

/// Drops every chat notification. Used on every platform other than Android.
class NoopChatNotificationPresenter implements ChatNotificationPresenter {
  const NoopChatNotificationPresenter();

  @override
  Future<void> showMessage({
    required String baseId,
    required String baseName,
    required String senderName,
    required String preview,
    DateTime? sentAt,
  }) async {}

  @override
  Future<void> appendOwnReply({
    required String baseId,
    required String baseName,
    required String text,
  }) async {}

  @override
  Future<void> appendStatus({
    required String baseId,
    required String baseName,
    required String text,
  }) async {}

  @override
  Future<void> clearBase(String baseId) async {}
}
