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
import 'package:moonbase_skeleton/features/notifications/domain/decide_notification_open.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/call_notification_providers.dart';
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
      _clearPendingNotification(ref);
    case NotificationOpenSelect(:final baseId, :final goHome):
      Base? match;
      for (final Base base in bases) {
        if (base.id.value == baseId) {
          match = base;
          break;
        }
      }
      if (match == null) {
        _clearPendingNotification(ref);
        return;
      }
      final bool location = ref.read(pendingNotificationOpensLocationProvider);
      ref.read(selectedBaseProvider.notifier).state = match;
      ref.read(pendingHomeTabProvider.notifier).state =
          location ? locationHomeTab : chatsHomeTab;
      if (location) {
        ref.read(pendingLocationRefreshProvider.notifier).state = baseId;
      }
      if (goHome) {
        ref.read(routerProvider).go('/home');
      }
      _clearPendingNotification(ref);
  }
}

void _clearPendingNotification(Ref ref) {
  ref.read(pendingNotificationOpensLocationProvider.notifier).state = false;
  ref.read(pendingNotificationBaseIdProvider.notifier).state = null;
}

/// Accept recorded by the ring plugin, held until sign-in and the base list settle.
final pendingRingAcceptProvider =
    StateProvider<PendingRingAccept?>((ref) => null);

/// Foreground rings, and Accept / missed-call launches, for the life of the app.
final ringBindingProvider = Provider<void>((ref) {
  final RingPresenter presenter = ref.watch(ringPresenterProvider);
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
    unawaited(_deliverForegroundRing(presenter, message));
  });
  unawaited(_pullRingLaunches(ref));
  ref.onDispose(() {
    unawaited(pending.cancel());
    unawaited(messages.cancel());
  });
});

Future<void> _deliverForegroundRing(
  RingPresenter presenter,
  RemoteMessage message,
) async {
  try {
    await deliverRingPush(
      data: ringPushData(message.data),
      presenter: presenter,
    );
  } catch (error, stackTrace) {
    debugPrint('ring push failed: $error\n$stackTrace');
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
      ref.read(pendingNotificationOpensLocationProvider.notifier).state = false;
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
