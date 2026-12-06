/// A `chat_message` FCM data payload, after string-only parsing.
class ChatMessagePush {
  const ChatMessagePush({
    required this.baseId,
    required this.messageId,
    required this.baseName,
    required this.senderName,
    required this.preview,
    required this.recipientUid,
    required this.sentAtMs,
  });

  final String baseId;
  final String messageId;
  final String baseName;
  final String senderName;
  final String preview;
  final String recipientUid;
  final int? sentAtMs;
}

/// Returns a [ChatMessagePush] when [data] is a well-formed `chat_message`.
ChatMessagePush? parseChatPush(Map<String, String> data) {
  if (data['type'] != 'chat_message') return null;
  final String baseId = data['baseId']?.trim() ?? '';
  final String messageId = data['messageId']?.trim() ?? '';
  if (baseId.isEmpty || messageId.isEmpty) return null;
  final String preview = data['preview'] ?? '';
  final String sentRaw = data['sentAtMs']?.trim() ?? '';
  final int? sentAtMs = int.tryParse(sentRaw);
  return ChatMessagePush(
    baseId: baseId,
    messageId: messageId,
    baseName: _nonEmpty(data['baseName'], 'MoonBase'),
    senderName: _nonEmpty(data['senderName'], 'Someone'),
    preview: preview,
    recipientUid: data['recipientUid']?.trim() ?? '',
    sentAtMs: sentAtMs,
  );
}

String _nonEmpty(String? value, String fallback) {
  final String trimmed = value?.trim() ?? '';
  return trimmed.isEmpty ? fallback : trimmed;
}
