import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/opened_push_message.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/push_message_opens.dart';

/// Delivers call, chat, and location-request taps from a cold start and later.
///
/// Other message types are ignored. A failure to read the message is logged
/// and does not surface in the UI.
class CallNotificationOpens {
  CallNotificationOpens({
    required PushMessageOpens messages,
    required void Function(OpenedNotification open) onOpened,
  })  : _messages = messages,
        _onOpened = onOpened;

  final PushMessageOpens _messages;
  final void Function(OpenedNotification open) _onOpened;

  StreamSubscription<OpenedPushMessage> listen() {
    return _messages.onMessageOpenedApp.listen(
      _dispatch,
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('notification open failed: $error\n$stackTrace');
      },
    );
  }

  Future<void> deliverInitial() async {
    try {
      _dispatch(await _messages.getInitialMessage());
    } catch (error, stackTrace) {
      debugPrint('notification open failed: $error\n$stackTrace');
    }
  }

  void _dispatch(OpenedPushMessage? message) {
    if (message == null) return;
    final OpenedNotification? open = openedNotification(message);
    if (open == null) return;
    _onOpened(open);
  }
}
