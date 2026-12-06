import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/chat_notification_tray.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/call_notification_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';
import 'package:moonbase_skeleton/router.dart';

/// Override at app root with the platform tray.
final chatNotificationTrayProvider = Provider<ChatNotificationTray>((ref) {
  throw UnimplementedError('Provide ChatNotificationTray in main.dart');
});

/// Current home bottom-nav index. [HomeScreen] writes the selection.
/// Watching the signed-in uid resets to tab 0 when the account changes.
final homeTabIndexProvider = StateProvider<int>((ref) {
  ref.watch(
    signedInUserIdProvider.select((async) => async.asData?.value?.value),
  );
  return 0;
});

/// App lifecycle for derived "chat is visible" checks.
final appLifecycleProvider =
    NotifierProvider<AppLifecycleNotifier, AppLifecycleState>(
  AppLifecycleNotifier.new,
);

class AppLifecycleNotifier extends Notifier<AppLifecycleState>
    with WidgetsBindingObserver {
  @override
  AppLifecycleState build() {
    final AppLifecycleState current =
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() => WidgetsBinding.instance.removeObserver(this));
    return current;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    this.state = state;
  }
}

/// Current go_router path; rebuilds when the route changes.
final currentRoutePathProvider = Provider<String>((ref) {
  final router = ref.watch(routerProvider);
  void listener() => ref.invalidateSelf();
  router.routerDelegate.addListener(listener);
  ref.onDispose(() => router.routerDelegate.removeListener(listener));
  return router.state.uri.path;
});

/// Base id of the chat the user is looking at, or null.
///
/// Derived from resumed + `/home` + Chats tab + the base the chat screen
/// shows ([effectiveSelectedBaseProvider]). Not a flag any screen sets.
final visibleChatBaseIdProvider = Provider<String?>((ref) {
  if (ref.watch(appLifecycleProvider) != AppLifecycleState.resumed) {
    return null;
  }
  if (ref.watch(currentRoutePathProvider) != '/home') return null;
  if (ref.watch(homeTabIndexProvider) != chatsHomeTab) return null;
  final Base? base = ref.watch(effectiveSelectedBaseProvider);
  return base?.id.value;
});

/// Clears a base's chat notification whenever that chat becomes visible.
final clearVisibleChatNotificationProvider = Provider<void>((ref) {
  ref.listen<String?>(visibleChatBaseIdProvider, (String? previous, String? next) {
    if (next == null) return;
    unawaited(() async {
      try {
        await ref.read(chatNotificationTrayProvider).clearBase(next);
      } catch (error, stackTrace) {
        debugPrint('clear chat notification failed: $error\n$stackTrace');
      }
    }());
  });
});
