import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_route.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/locked_call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:moonbase_skeleton/chat_push.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/features/calls/data/platform/device_lock_for_platform.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/local_chat_notification_presenter.dart';
import 'package:moonbase_skeleton/features/notifications/domain/chat_notification_payload.dart';
import 'package:moonbase_skeleton/features/notifications/domain/decide_notification_open.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_presenter.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/call_notification_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/chat_notification_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';
import 'package:moonbase_skeleton/ring_push.dart';
import 'package:moonbase_skeleton/router.dart';

/// Applies a pending notification tap once auth and the base list settle.
///
/// Lives outside the notifications feature so that feature does not import
/// bases, auth, or the router. Listens do not replay the current value;
/// each of the three providers notifies when it changes, and the initial
/// message arrives after this provider is watched.
final applyPendingNotificationOpenProvider = Provider<void>((ref) {
  ref.listen<String?>(pendingNotificationBaseIdProvider, (_, __) {
    _applyPendingNotificationOpen(ref);
  });
  ref.listen<AsyncValue<UserId?>>(signedInUserIdProvider, (_, __) {
    _applyPendingNotificationOpen(ref);
  });
  ref.listen<AsyncValue<List<Base>>>(basesListProvider, (_, __) {
    _applyPendingNotificationOpen(ref);
  });
});

/// Watched once from the app widget. Registers the tap listener and the opener.
final callNotificationBindingProvider = Provider<void>((ref) {
  ref.watch(applyPendingNotificationOpenProvider);
  ref.watch(callNotificationOpensProvider);
});

void _applyPendingNotificationOpen(Ref ref) {
  final String? pending = ref.read(pendingNotificationBaseIdProvider);
  final AsyncValue<UserId?> user = ref.read(signedInUserIdProvider);
  final AsyncValue<List<Base>> basesAsync = ref.read(basesListProvider);
  final List<Base> bases = basesAsync.asData?.value ?? const <Base>[];
  final NotificationOpenAction action = decideNotificationOpen(
    pendingBaseId: pending,
    userLoading: user.isLoading,
    signedIn: user.asData?.value != null,
    basesLoading: basesAsync.isLoading,
    basesFailed: basesAsync.hasError,
    baseIds: <String>[for (final Base base in bases) base.id.value],
    currentPath: ref.read(routerProvider).state.uri.path,
  );

  switch (action) {
    case NotificationOpenWait():
      return;
    case NotificationOpenIgnore():
      ref.read(pendingNotificationBaseIdProvider.notifier).state = null;
    case NotificationOpenSelect(:final baseId, :final goHome):
      Base? match;
      for (final Base base in bases) {
        if (base.id.value == baseId) {
          match = base;
          break;
        }
      }
      if (match == null) {
        ref.read(pendingNotificationBaseIdProvider.notifier).state = null;
        return;
      }
      ref.read(selectedBaseProvider.notifier).state = match;
      ref.read(pendingHomeTabProvider.notifier).state = chatsHomeTab;
      if (goHome) {
        ref.read(routerProvider).go('/home');
      }
      ref.read(pendingNotificationBaseIdProvider.notifier).state = null;
  }
}

/// Accept recorded by the ring plugin, held until sign-in and the base list settle.
final pendingRingAcceptProvider =
    StateProvider<PendingRingAccept?>((ref) => null);

/// Foreground FCM (ring + chat), and Accept / missed-call launches.
final ringBindingProvider = Provider<void>((ref) {
  final RingPresenter presenter = ref.watch(ringPresenterProvider);
  final ChatNotificationPresenter chatPresenter =
      ref.watch(chatNotificationPresenterProvider);
  ref.listen<PendingRingAccept?>(pendingRingAcceptProvider, (_, __) {
    _applyPendingRingAccept(ref);
  });
  ref.listen<AsyncValue<UserId?>>(signedInUserIdProvider, (_, __) {
    _applyPendingRingAccept(ref);
  });
  ref.listen<AsyncValue<List<Base>>>(basesListProvider, (_, __) {
    _applyPendingRingAccept(ref);
  });

  final StreamSubscription<void> pending = presenter.pendingChanges.listen((_) {
    unawaited(_pullRingLaunches(ref));
  });
  final StreamSubscription<RemoteMessage> messages =
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    unawaited(_deliverForegroundPush(ref, chatPresenter, presenter, message));
  });
  unawaited(_pullRingLaunches(ref));
  ref.onDispose(() {
    unawaited(pending.cancel());
    unawaited(messages.cancel());
  });
});

/// FLN taps and cold-start launch details → [pendingNotificationBaseIdProvider].
final chatLocalNotificationBindingProvider = Provider<void>((ref) {
  final ChatNotificationPresenter presenter =
      ref.watch(chatNotificationPresenterProvider);
  if (presenter is! LocalChatNotificationPresenter) return;

  void onTapPayload(String? payload) {
    final String? baseId = chatNotificationBaseId(payload);
    if (baseId == null || baseId.isEmpty) return;
    ref.read(pendingNotificationBaseIdProvider.notifier).state = baseId;
  }

  void onResponse(NotificationResponse response) {
    if (response.actionId == kChatReplyActionId) {
      unawaited(
        dispatchFlnChatNotificationResponse(
          response,
          presenter: presenter,
          deviceLock: deviceLockForPlatform(),
          prefs: ref.read(sharedPrefsProvider),
        ),
      );
      return;
    }
    onTapPayload(response.payload);
  }

  // Set the foreground handler before any path awaits init.
  presenter.onResponse = onResponse;
  unawaited(() async {
    try {
      await presenter.ensureInitialized();
      final NotificationAppLaunchDetails? launch =
          await presenter.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        onTapPayload(launch!.notificationResponse?.payload);
      }
    } catch (error, stackTrace) {
      debugPrint('chat local notification init failed: $error\n$stackTrace');
    }
  }());
});

Future<void> _deliverForegroundPush(
  Ref ref,
  ChatNotificationPresenter chatPresenter,
  RingPresenter ringPresenter,
  RemoteMessage message,
) async {
  try {
    await deliverPush(
      data: ringPushData(message.data),
      chatPresenter: chatPresenter,
      ringPresenter: ringPresenter,
      visibleChatBaseId: ref.read(visibleChatBaseIdProvider),
    );
  } catch (error, stackTrace) {
    debugPrint('push failed: $error\n$stackTrace');
  }
}

Future<void> _pullRingLaunches(Ref ref) async {
  final RingPresenter presenter = ref.read(ringPresenterProvider);
  try {
    final PendingRingAccept? accept =
        await presenter.readAndClearPendingAccept();
    final String? baseId = await presenter.readAndClearPendingBaseOpen();
    if (accept != null) {
      ref.read(pendingRingAcceptProvider.notifier).state = accept;
    }
    final String trimmed = baseId?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      ref.read(pendingNotificationBaseIdProvider.notifier).state = trimmed;
    }
  } catch (error, stackTrace) {
    debugPrint('ring launch read failed: $error\n$stackTrace');
  }
}

void _applyPendingRingAccept(Ref ref) {
  final PendingRingAccept? pending = ref.read(pendingRingAcceptProvider);
  if (pending == null) return;
  if (isPendingAcceptReplay(pending, DateTime.now())) {
    ref.read(pendingRingAcceptProvider.notifier).state = null;
    unawaited(_endLockedCallQuietly(ref));
    return;
  }
  final AsyncValue<UserId?> user = ref.read(signedInUserIdProvider);
  final AsyncValue<List<Base>> basesAsync = ref.read(basesListProvider);
  if (user.isLoading || basesAsync.isLoading) return;
  if (user.asData?.value == null || basesAsync.hasError) {
    ref.read(pendingRingAcceptProvider.notifier).state = null;
    unawaited(_endLockedCallQuietly(ref));
    return;
  }
  final List<Base> bases = basesAsync.asData?.value ?? const <Base>[];
  Base? match;
  for (final Base base in bases) {
    if (base.id.value == pending.baseId) {
      match = base;
      break;
    }
  }
  if (match == null) {
    ref.read(pendingRingAcceptProvider.notifier).state = null;
    unawaited(_endLockedCallQuietly(ref));
    return;
  }
  ref.read(pendingRingAcceptProvider.notifier).state = null;
  ref.read(selectedBaseProvider.notifier).state = match;
  ref.read(pendingHomeTabProvider.notifier).state = chatsHomeTab;
  unawaited(openAndJoinRingAccept(ref.container, pending));
}

Future<void> _endLockedCallQuietly(Ref ref) async {
  try {
    await ref.read(ringPresenterProvider).endLockedCall();
  } catch (error, stackTrace) {
    debugPrint('end locked call failed: $error\n$stackTrace');
  }
}

/// Joins a pending Accept. Reads the locked-call claim before leaving any
/// current call. A locked claim for this base goes straight to the call
/// screen; otherwise home mounts first so chat can hear a join failure.
Future<void> openAndJoinRingAccept(
  ProviderContainer container,
  PendingRingAccept accept,
) async {
  final RingPresenter presenter = container.read(ringPresenterProvider);
  final LockedCall? claim = await presenter.readLockedCall();
  container.read(lockedCallModeProvider.notifier).state = claim;

  final bool lockedForAccept = claim != null && claim.baseId == accept.baseId;
  if (lockedForAccept) {
    final String location = callLocation(accept.baseId);
    final router = container.read(routerProvider);
    if (router.state.uri.path != location) {
      router.go(location);
    }
    final bool joined = await _leaveAndJoin(container, accept);
    if (!joined) {
      try {
        await presenter.endLockedCall();
        container.read(lockedCallModeProvider.notifier).state =
            await presenter.readLockedCall();
      } catch (error, stackTrace) {
        debugPrint('end locked call failed: $error\n$stackTrace');
      }
      container.read(routerProvider).go('/home');
    }
    return;
  }

  final router = container.read(routerProvider);
  if (router.state.uri.path != '/home') {
    router.go('/home');
  }
  // Home builds the Chats tab on the next frame. Join on the frame after
  // that, so the chat screen is listening for a call-ended failure.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_leaveJoinAndPush(container, accept));
    });
  });
  WidgetsBinding.instance.ensureVisualUpdate();
}

Future<void> _leaveJoinAndPush(
  ProviderContainer container,
  PendingRingAccept accept,
) async {
  final bool joined = await _leaveAndJoin(container, accept);
  if (!joined) return;
  final String location = callLocation(accept.baseId);
  final router = container.read(routerProvider);
  if (router.state.uri.path != location) {
    unawaited(router.push(location));
  }
}

Future<bool> _leaveAndJoin(
  ProviderContainer container,
  PendingRingAccept accept,
) async {
  final snapshot = container.read(callMediaSessionProvider).current;
  final bool busy = snapshot.state == CallSessionState.connecting ||
      snapshot.state == CallSessionState.connected ||
      snapshot.state == CallSessionState.reconnecting;
  final bool sameCall = snapshot.callId?.value == accept.callId;
  if (busy && !sameCall) {
    final left =
        await container.read(leaveCallUseCaseProvider)(const NoParams());
    if (left.isLeft) {
      debugPrint('ring accept could not leave the current call');
      return false;
    }
  }
  final CallScope scope = CallScope.base(BaseId(accept.baseId));
  if (!busy || !sameCall) {
    unawaited(
      container.read(callControllerProvider(scope).notifier).join(
            callId: CallId(accept.callId),
          ),
    );
  }
  return true;
}
