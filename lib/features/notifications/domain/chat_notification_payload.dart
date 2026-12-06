/// FLN notification payload: base id for taps, plus recipient for quick reply.
///
/// Format is `baseId` + unit separator + `recipientUid`. A plain base id
/// (no separator) still opens the chat; reply then fails the uid check.
const String kChatNotificationPayloadSeparator = '\u001f';

class ChatNotificationPayload {
  const ChatNotificationPayload({
    required this.baseId,
    required this.recipientUid,
  });

  final String baseId;
  final String recipientUid;
}

String encodeChatNotificationPayload({
  required String baseId,
  required String recipientUid,
}) {
  return '$baseId$kChatNotificationPayloadSeparator$recipientUid';
}

/// Parses an FLN payload. Plain base ids (Part 2 taps) still yield a payload
/// with an empty [ChatNotificationPayload.recipientUid].
ChatNotificationPayload? parseChatNotificationPayload(String? raw) {
  final String trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  final int sep = trimmed.indexOf(kChatNotificationPayloadSeparator);
  if (sep < 0) {
    return ChatNotificationPayload(baseId: trimmed, recipientUid: '');
  }
  final String baseId = trimmed.substring(0, sep).trim();
  if (baseId.isEmpty) return null;
  final String recipientUid =
      sep + 1 < trimmed.length ? trimmed.substring(sep + 1).trim() : '';
  return ChatNotificationPayload(baseId: baseId, recipientUid: recipientUid);
}

String? chatNotificationBaseId(String? raw) {
  return parseChatNotificationPayload(raw)?.baseId;
}
