import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/device_lock.dart';
import 'package:moonbase_skeleton/features/chat/data/build_background_send_message.dart';
import 'package:moonbase_skeleton/features/chat/data/reply_without_unlocking_prefs.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_presenter.dart';
import 'package:moonbase_skeleton/firebase_options.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Quick-reply from a chat notification. Never touches the chat outbox.
Future<void> handleChatReply({
  required String baseId,
  required String recipientUid,
  required String text,
  required ChatNotificationPresenter presenter,
  required DeviceLock deviceLock,
  required SharedPreferences prefs,
  SendMessage? sendMessage,
  String? Function()? readCurrentUid,
  Future<void> Function()? ensureFirebase,
}) async {
  final String trimmed = text.trim();
  if (trimmed.isEmpty) return;

  final bool allowWithoutUnlock = replyWithoutUnlocking(prefs);
  if (!allowWithoutUnlock && await deviceLock.isDeviceLocked()) {
    await presenter.appendStatus(
      baseId: baseId,
      text: 'Unlock your phone to reply.',
    );
    return;
  }

  if (ensureFirebase != null) {
    await ensureFirebase();
  } else if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  final String? uid =
      readCurrentUid?.call() ?? FirebaseAuth.instance.currentUser?.uid;
  if (uid == null || uid != recipientUid) {
    await presenter.appendStatus(
      baseId: baseId,
      text: 'Open MoonBase to reply.',
    );
    return;
  }

  final SendMessage send = sendMessage ?? buildBackgroundSendMessage();
  final result = await send(
    SendMessageParams(
      baseId: BaseId(baseId),
      userId: UserId(uid),
      content: trimmed,
    ),
  );

  await result.match(
    (Failure failure) async {
      if (failure is NetworkTimeoutFailure) {
        await presenter.appendOwnReply(
          baseId: baseId,
          text: '$trimmed (sending when online)',
        );
        return;
      }
      await presenter.appendStatus(
        baseId: baseId,
        text: "Couldn't send. Open MoonBase to try again.",
      );
    },
    (_) async {
      await presenter.appendOwnReply(baseId: baseId, text: trimmed);
    },
  );
}
