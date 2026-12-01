import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/opened_push_message.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/push_message_opens.dart';

/// Delivers `call_started` base ids from a cold start and later taps.
///
/// Other message types are ignored. A failure to read the message is logged
/// and does not surface in the UI.
class CallNotificationOpens {
  CallNotificationOpens({
    required PushMessageOpens messages,
    required void Function(String baseId) onCallStarted,
  })  : _messages = messages,
        _onCallStarted = onCallStarted;

  final PushMessageOpens _messages;
  final void Function(String baseId) _onCallStarted;

  StreamSubscription<OpenedPushMessage> listen() {
    return _messages.onMessageOpenedApp.listen(
      _dispatch,
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('call notification open failed: $error\n$stackTrace');
      },
    );
  }

  Future<void> deliverInitial() async {
    try {
      _dispatch(await _messages.getInitialMessage());
    } catch (error, stackTrace) {
      debugPrint('call notification open failed: $error\n$stackTrace');
    }
  }

  void _dispatch(OpenedPushMessage? message) {
    if (message == null) return;
    final String? baseId = callStartedBaseId(message);
    if (baseId == null) return;
    _onCallStarted(baseId);
  }
}
