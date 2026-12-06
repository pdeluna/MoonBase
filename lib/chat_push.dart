import 'package:moonbase_skeleton/features/notifications/domain/chat_message_push.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_presenter.dart';

export 'package:moonbase_skeleton/features/notifications/domain/chat_message_push.dart';

/// Foreground and background chat messages share this path.
///
/// Non-`chat_message` payloads are ignored. When [visibleBaseId] matches the
/// push base, nothing is shown (the user is already in that chat).
Future<void> deliverChatPush({
  required Map<String, String> data,
  required ChatNotificationPresenter presenter,
  String? visibleBaseId,
}) async {
  final ChatMessagePush? parsed = parseChatPush(data);
  if (parsed == null) return;
  if (visibleBaseId != null && visibleBaseId == parsed.baseId) return;
  await presenter.showMessage(
    baseId: parsed.baseId,
    baseName: parsed.baseName,
    senderName: parsed.senderName,
    preview: parsed.preview,
    sentAt: parsed.sentAtMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(parsed.sentAtMs!),
  );
}
