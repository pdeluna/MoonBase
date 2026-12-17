import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart'
    as bases;
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/call_notification_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';

/// Zero-size, in `HomeScreen`'s `Stack` (like
/// `CallNotificationPermissionGate`), so it lives as long as the home screen
/// does, whichever tab is showing (A2).
///
/// It asks [LocationAutoRefresher] to refresh the user's own location:
/// - when the selected base's feed first arrives (app open, base change);
/// - when MoonBase returns to the foreground;
/// - when the Location tab becomes visible.
///
/// The automatic permission prompt is only passed through while
/// [locationTabVisible] is true. It reacts to `resumed` only, like
/// `CallCameraPauser`. Closing the OS permission dialog can also produce
/// `resumed`; the throttle absorbs it.
class LocationAutoRefreshHost extends ConsumerStatefulWidget {
  const LocationAutoRefreshHost({
    super.key,
    required this.locationTabVisible,
  });

  /// True while the home screen is showing the Location tab.
  final bool locationTabVisible;

  @override
  ConsumerState<LocationAutoRefreshHost> createState() =>
      _LocationAutoRefreshHostState();
}

class _LocationAutoRefreshHostState
    extends ConsumerState<LocationAutoRefreshHost> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(LocationAutoRefreshHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.locationTabVisible && widget.locationTabVisible) {
      _maybeRefresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _maybeRefresh();
  }

  void _maybeRefresh() {
    if (!mounted) return;
    final base = ref.read(bases.effectiveSelectedBaseProvider);
    final uid = ref.read(currentUserIdProvider);
    if (base == null || uid == null || uid.isEmpty) return;
    final me = UserId(uid);
    final feed = ref.read(baseLocationFeedProvider(base.id)).valueOrNull;
    final mine = feed?.locations.where((location) => location.uid == me);
    final live = mine != null &&
        mine.isNotEmpty &&
        isLiveShare(mine.first, now: ref.read(locationClockProvider)());
    unawaited(
      ref.read(locationAutoRefresherProvider).maybeRefresh(
            baseId: base.id,
            uid: me,
            isSharing: feed?.isSharing(me) ?? false,
            isLive: live,
            locationTabVisible: widget.locationTabVisible,
          ),
    );
  }

  /// One refresh from tapping an ask notification, past the throttle.
  /// A live session writes through its own controller so `liveUntil` stays.
  Future<void> _forcedRefresh(String baseId) async {
    if (!mounted) return;
    final pending = ref.read(pendingLocationRefreshProvider);
    final base = ref.read(bases.effectiveSelectedBaseProvider);
    final uid = ref.read(currentUserIdProvider);
    if (pending == null || base == null || uid == null || uid.isEmpty) return;
    if (base.id.value != pending || pending != baseId) return;
    ref.read(pendingLocationRefreshProvider.notifier).state = null;
    final me = UserId(uid);
    final feed = ref.read(baseLocationFeedProvider(base.id)).valueOrNull;
    final mine = feed?.locations.where((location) => location.uid == me);
    final live = mine != null &&
        mine.isNotEmpty &&
        isLiveShare(mine.first, now: ref.read(locationClockProvider)());
    if (live) {
      await ref.read(liveLocationControllerProvider.notifier).refreshNow();
      return;
    }
    await ref.read(locationAutoRefresherProvider).maybeRefresh(
          baseId: base.id,
          uid: me,
          isSharing: feed?.isSharing(me) ?? false,
          locationTabVisible: true,
          ignoreThrottle: true,
        );
  }

  @override
  Widget build(BuildContext context) {
    final base = ref.watch(bases.effectiveSelectedBaseProvider);
    final uid = ref.watch(currentUserIdProvider);
    if (base == null || uid == null || uid.isEmpty) {
      return const SizedBox.shrink();
    }
    // Watching keeps the base's feed subscription alive for the session.
    ref.watch(baseLocationFeedProvider(base.id));
    ref.listen<AsyncValue<LocationFeed>>(
      baseLocationFeedProvider(base.id),
      (previous, next) {
        if (previous?.valueOrNull == null && next.valueOrNull != null) {
          _maybeRefresh();
        }
      },
    );
    ref.listen<String?>(pendingLocationRefreshProvider, (previous, next) {
      if (next != null) unawaited(_forcedRefresh(next));
    });
    final pending = ref.watch(pendingLocationRefreshProvider);
    if (pending != null && pending == base.id.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_forcedRefresh(pending));
      });
    }
    return const SizedBox.shrink();
  }
}
