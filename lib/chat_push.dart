import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/device_lock_for_platform.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/device_lock.dart';
import 'package:moonbase_skeleton/features/chat/data/handle_chat_reply.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/local_chat_notification_presenter.dart';
import 'package:moonbase_skeleton/features/notifications/domain/chat_message_push.dart';
import 'package:moonbase_skeleton/features/notifications/domain/chat_notification_payload.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_presenter.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    recipientUid: parsed.recipientUid,
    sentAt: parsed.sentAtMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(parsed.sentAtMs!),
  );
}

/// FLN background entry point for reply actions.
///
/// Must stay a top-level function with [pragma] so the plugin can invoke it
/// from a background isolate. Taps while terminated use launch details.
@pragma('vm:entry-point')
void flnChatNotificationBackground(NotificationResponse response) {
  unawaited(dispatchFlnChatNotificationResponse(response));
}

/// Shared by the background entry point and the foreground response handler.
Future<void> dispatchFlnChatNotificationResponse(
  NotificationResponse response, {
  ChatNotificationPresenter? presenter,
  DeviceLock? deviceLock,
  SharedPreferences? prefs,
}) async {
  if (response.actionId != kChatReplyActionId) return;
  final ChatNotificationPayload? parsed =
      parseChatNotificationPayload(response.payload);
  if (parsed == null) return;

  WidgetsFlutterBinding.ensureInitialized();

  final SharedPreferences resolvedPrefs =
      prefs ?? await SharedPreferences.getInstance();
  final ChatNotificationPresenter resolvedPresenter =
      presenter ?? LocalChatNotificationPresenter();
  final DeviceLock resolvedLock = deviceLock ?? deviceLockForPlatform();

  await handleChatReply(
    baseId: parsed.baseId,
    recipientUid: parsed.recipientUid,
    text: response.input ?? '',
    presenter: resolvedPresenter,
    deviceLock: resolvedLock,
    prefs: resolvedPrefs,
  );
}
