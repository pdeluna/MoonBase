import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/opened_push_message.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/push_message_opens.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/call_notification_opens.dart';

/// Base id from a tapped call, chat, or location-request notification.
///
/// Held until the signed-in base list can select that base or drop the tap.
final pendingNotificationBaseIdProvider = StateProvider<String?>((ref) => null);

/// True when the pending tap should open Location and refresh once.
/// Set in the same turn as [pendingNotificationBaseIdProvider], before it.
final pendingNotificationOpensLocationProvider =
    StateProvider<bool>((ref) => false);

/// Base id of an ask-notification tap waiting for one location refresh.
final pendingLocationRefreshProvider = StateProvider<String?>((ref) => null);

/// Chats tab on the home screen. The home screen applies this once mounted.
const int chatsHomeTab = 1;

/// Location tab on the home screen. Same order as the home screen's pages.
const int locationHomeTab = 2;

/// Home tab requested before the home screen is mounted. Cleared once applied.
final pendingHomeTabProvider = StateProvider<int?>((ref) => null);

final pushMessageOpensProvider = Provider<PushMessageOpens>((ref) {
  throw UnimplementedError('Provide PushMessageOpens in main.dart');
});

/// Watched once from the app. Sets [pendingNotificationBaseIdProvider] for a
/// `call_started`, `chat_message`, or `location_request` tap and ignores
/// every other message.
final callNotificationOpensProvider = Provider<void>((ref) {
  final CallNotificationOpens opens = CallNotificationOpens(
    messages: ref.watch(pushMessageOpensProvider),
    onOpened: (OpenedNotification open) {
      ref.read(pendingNotificationOpensLocationProvider.notifier).state =
          open.location;
      ref.read(pendingNotificationBaseIdProvider.notifier).state = open.baseId;
    },
  );
  final StreamSubscription<OpenedPushMessage> subscription = opens.listen();
  unawaited(opens.deliverInitial());
  ref.onDispose(subscription.cancel);
});
