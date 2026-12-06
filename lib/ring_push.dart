import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:moonbase_skeleton/chat_push.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/noop_ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/plugin_ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/local_chat_notification_presenter.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/noop_chat_notification_presenter.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_presenter.dart';

/// Foreground and background messages share this path.
///
/// Anything other than `ring` or `ring_cancel` is ignored. A duplicate or
/// older ring is not shown. A cancel is sent on only when it matches the
/// ringing record. The missed notice is posted from that claim, and only
/// for `cancelled` or `call_ended`.
Future<void> deliverRingPush({
  required Map<String, String> data,
  required RingPresenter presenter,
}) async {
  final ParsedRingPush? parsed = parseRingPush(data);
  switch (parsed) {
    case null:
      return;
    case ParsedRing(:final ring):
      final ShownRing? shown =
          await presenter.current(ring.baseId, ring.callId);
      if (!shouldShowRing(ring, shown)) return;
      await presenter.show(ring);
    case ParsedRingCancel(:final cancel):
      final ShownRing? shown =
          await presenter.current(cancel.baseId, cancel.callId);
      if (!shouldCancelRing(shown, cancel)) return;
      await presenter.cancel(cancel);
  }
}

/// Routes FCM data to ring or chat delivery. One place for both isolates.
Future<void> deliverPush({
  required Map<String, String> data,
  required ChatNotificationPresenter chatPresenter,
  required RingPresenter ringPresenter,
  String? visibleChatBaseId,
}) async {
  final String? type = data['type'];
  if (type == 'chat_message') {
    await deliverChatPush(
      data: data,
      presenter: chatPresenter,
      visibleBaseId: visibleChatBaseId,
    );
    return;
  }
  if (type == 'ring' || type == 'ring_cancel') {
    await deliverRingPush(data: data, presenter: ringPresenter);
  }
}

/// FCM data values are strings. Anything else is dropped, so a ring missing
/// a required field is ignored rather than shown with a coerced value.
Map<String, String> ringPushData(Map<String, dynamic> data) {
  final Map<String, String> out = <String, String>{};
  for (final MapEntry<String, dynamic> entry in data.entries) {
    final Object? value = entry.value;
    if (value is String) out[entry.key] = value;
  }
  return out;
}

RingPresenter ringPresenterForPlatform() {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return PluginRingPresenter();
  }
  return const NoopRingPresenter();
}

ChatNotificationPresenter chatNotificationPresenterForPlatform() {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return LocalChatNotificationPresenter();
  }
  return const NoopChatNotificationPresenter();
}

@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await deliverPush(
      data: ringPushData(message.data),
      chatPresenter: chatNotificationPresenterForPlatform(),
      ringPresenter: ringPresenterForPlatform(),
    );
  } catch (error, stackTrace) {
    debugPrint('push failed: $error\n$stackTrace');
  }
}
