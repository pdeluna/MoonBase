import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/notifications/domain/decide_call_open.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/call_notification_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';
import 'package:moonbase_skeleton/router.dart';

/// Applies a pending call-notification tap once auth and the base list settle.
///
/// Lives outside the notifications feature so that feature does not import
/// bases, auth, or the router. Listens do not replay the current value;
/// each of the three providers notifies when it changes, and the initial
/// message arrives after this provider is watched.
final applyPendingCallOpenProvider = Provider<void>((ref) {
  ref.listen<String?>(pendingCallBaseIdProvider, (_, __) {
    _applyPendingCallOpen(ref);
  });
  ref.listen<AsyncValue<UserId?>>(signedInUserIdProvider, (_, __) {
    _applyPendingCallOpen(ref);
  });
  ref.listen<AsyncValue<List<Base>>>(basesListProvider, (_, __) {
    _applyPendingCallOpen(ref);
  });
});

/// Watched once from the app widget. Registers the tap listener and the opener.
final callNotificationBindingProvider = Provider<void>((ref) {
  ref.watch(applyPendingCallOpenProvider);
  ref.watch(callNotificationOpensProvider);
});

void _applyPendingCallOpen(Ref ref) {
  final String? pending = ref.read(pendingCallBaseIdProvider);
  final AsyncValue<UserId?> user = ref.read(signedInUserIdProvider);
  final AsyncValue<List<Base>> basesAsync = ref.read(basesListProvider);
  final List<Base> bases = basesAsync.asData?.value ?? const <Base>[];
  final CallOpenAction action = decideCallOpen(
    pendingBaseId: pending,
    userLoading: user.isLoading,
    signedIn: user.asData?.value != null,
    basesLoading: basesAsync.isLoading,
    basesFailed: basesAsync.hasError,
    baseIds: <String>[for (final Base base in bases) base.id.value],
    currentPath: ref.read(routerProvider).state.uri.path,
  );

  switch (action) {
    case CallOpenWait():
      return;
    case CallOpenIgnore():
      ref.read(pendingCallBaseIdProvider.notifier).state = null;
    case CallOpenSelect(:final baseId, :final goHome):
      Base? match;
      for (final Base base in bases) {
        if (base.id.value == baseId) {
          match = base;
          break;
        }
      }
      if (match == null) {
        ref.read(pendingCallBaseIdProvider.notifier).state = null;
        return;
      }
      ref.read(selectedBaseProvider.notifier).state = match;
      ref.read(pendingHomeTabProvider.notifier).state = chatsHomeTab;
      if (goHome) {
        ref.read(routerProvider).go('/home');
      }
      ref.read(pendingCallBaseIdProvider.notifier).state = null;
  }
}
