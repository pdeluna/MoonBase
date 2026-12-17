/// Data payload of a notification the user tapped, or that opened the app.
class OpenedPushMessage {
  const OpenedPushMessage({required this.data});

  final Map<String, String> data;
}

/// Where a tapped notification opens, once its base is known.
class OpenedNotification {
  const OpenedNotification({required this.baseId, required this.location});

  final String baseId;

  /// True for `location_request`: the Location tab, then one refresh.
  final bool location;
}

/// Base id for a `call_started`, `chat_message`, or `location_request` tap.
/// Anything else, including a blank id, is ignored.
String? notificationBaseId(OpenedPushMessage message) =>
    openedNotification(message)?.baseId;

/// Null when [notificationBaseId] would ignore the message.
OpenedNotification? openedNotification(OpenedPushMessage message) {
  final String? type = message.data['type'];
  final bool location = type == 'location_request';
  if (type != 'call_started' && type != 'chat_message' && !location) {
    return null;
  }
  final String baseId = message.data['baseId']?.trim() ?? '';
  if (baseId.isEmpty) return null;
  return OpenedNotification(baseId: baseId, location: location);
}
