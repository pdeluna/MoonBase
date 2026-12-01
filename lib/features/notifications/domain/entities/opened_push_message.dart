/// Data payload of a notification the user tapped, or that opened the app.
class OpenedPushMessage {
  const OpenedPushMessage({required this.data});

  final Map<String, String> data;
}

/// Base id for a `call_started` tap. Anything else, including a blank id, is
/// ignored. [callId] is not required to land.
String? callStartedBaseId(OpenedPushMessage message) {
  if (message.data['type'] != 'call_started') return null;
  final String baseId = message.data['baseId']?.trim() ?? '';
  if (baseId.isEmpty) return null;
  return baseId;
}
