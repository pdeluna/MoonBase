/// Data payload of a notification the user tapped, or that opened the app.
class OpenedPushMessage {
  const OpenedPushMessage({required this.data});

  final Map<String, String> data;
}

/// Base id for a `call_started` or `chat_message` tap. Anything else,
/// including a blank id, is ignored.
String? notificationBaseId(OpenedPushMessage message) {
  final String? type = message.data['type'];
  if (type != 'call_started' && type != 'chat_message') return null;
  final String baseId = message.data['baseId']?.trim() ?? '';
  if (baseId.isEmpty) return null;
  return baseId;
}
