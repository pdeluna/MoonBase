import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/platform_settings.dart';
import 'package:moonbase_skeleton/core/presentation/failure_presenter.dart';
import 'package:moonbase_skeleton/core/presentation/failure_snackbar.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart'
    as bases;
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/domain/failures/location_failures.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/presentation/controllers/live_location_controller.dart';
import 'package:moonbase_skeleton/features/location/presentation/controllers/location_actions_controller.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_pins.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/location_globe.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_launch.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_rows.dart';
import 'package:moonbase_skeleton/features/location/presentation/maps_uri.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_view_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/place_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/street/location_street_map.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/cached_locations_banner.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/location_row_tile.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/share_location_dialog.dart';

/// The Location tab on the home screen, for the selected base.
class LocationTab extends ConsumerWidget {
  const LocationTab({super.key});

  static const noBaseCopy = 'Pick a base to see who is sharing their location.';
  static const toggleTitle = 'Share my location with this base';
  static const shareSubtitle = 'Updates when you open MoonBase.';
  static const liveTitle = 'Live location';
  static const liveSubtitle =
      'Updates every 10 minutes, even with the screen off. '
      'Turns off after 2 hours without moving.';
  static const nobodyCopy = 'Nobody in this base is sharing their location.';
  static const feedErrorCopy = "Couldn't load locations.";
  static const namesErrorCopy = "Couldn't load names.";
  static const retryLabel = 'Retry';
  static const queuedCopy =
      "Saved on this phone. It'll sync when you're back online.";
  static const mapsFailedCopy = "Couldn't open Maps.";
  static const openSettingsLabel = 'Open settings';
  static const tryAgainLabel = 'Try again';
  static const streetLabel = 'Street';
  static const globeLabel = 'Globe';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = ref.watch(bases.effectiveSelectedBaseProvider);
    final uid = ref.watch(currentUserIdProvider);
    if (base == null || uid == null || uid.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(noBaseCopy, textAlign: TextAlign.center),
        ),
      );
    }
    return _LocationBody(
      key: ValueKey(base.id.value),
      baseId: base.id,
      baseName: base.name,
      me: UserId(uid),
    );
  }
}

class _LocationBody extends ConsumerWidget {
  const _LocationBody({
    super.key,
    required this.baseId,
    required this.baseName,
    required this.me,
  });

  final BaseId baseId;
  final String baseName;
  final UserId me;

  ({BaseId baseId, UserId uid}) get _key => (baseId: baseId, uid: me);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<LocationActionsState>(locationActionsProvider(_key), (
      previous,
      next,
    ) {
      final notice = next.notice;
      if (notice == null || notice.seq == previous?.notice?.seq) return;
      _showNotice(context, ref, notice);
    });

    ref.listen<LiveLocationState>(liveLocationControllerProvider, (
      previous,
      next,
    ) {
      final notice = next.notice;
      if (notice == null || notice.seq == previous?.notice?.seq) return;
      _showNotice(context, ref, notice);
    });

    final feedAsync = ref.watch(baseLocationFeedProvider(baseId));
    final membersAsync = ref.watch(locationMembersProvider(baseId));
    final now = ref.watch(locationNowProvider).valueOrNull ??
        ref.read(locationClockProvider)();
    final actions = ref.watch(locationActionsProvider(_key));
    final controller = ref.read(locationActionsProvider(_key).notifier);

    final feed = feedAsync.valueOrNull;
    if (feed == null) {
      if (feedAsync.hasError) {
        return _FeedError(
          error: feedAsync.error,
          onRetry: () => ref.invalidate(baseLocationFeedProvider(baseId)),
        );
      }
      return const Center(child: CircularProgressIndicator());
    }

    // A5: the toggle reads the unfiltered feed.
    final sharing = feed.isSharing(me);
    MemberLocation? mine;
    for (final location in feed.locations) {
      if (location.uid == me) mine = location;
    }
    final live = mine != null && isLiveShare(mine, now: now);
    final places = ref.watch(placeIndexProvider).valueOrNull;
    final rows = buildLocationRows(
      feed: feed,
      members: membersAsync.valueOrNull,
      me: me,
      now: now,
      placeOf: places == null ? null : (lat, lng) => places.nearest(lat, lng),
    );

    final globeOn = ref.watch(locationGlobeEnabledProvider);
    final view = ref.watch(locationViewProvider);
    final streetOn = ref.watch(locationStreetMapEnabledProvider);
    final showStreet = view == LocationView.street && rows.isNotEmpty;

    // The globe is the main view (top three quarters). The list of sharers
    // takes the bottom quarter and scrolls; the switch floats on the globe.
    return Column(
      children: [
        Expanded(
          flex: 3,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (showStreet)
                streetOn
                    ? LocationStreetMap(rows: rows)
                    : const ColoredBox(
                        key: Key('location-street-placeholder'),
                        color: Colors.grey,
                      )
              else if (globeOn)
                LocationGlobe(pins: globePinsFor(rows))
              else
                const ColoredBox(color: LocationGlobe.spaceColor),
              Positioned(
                left: 12,
                right: 12,
                top: 8,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CachedLocationsBanner(
                      freshness: feed.freshness,
                      hasRows: rows.isNotEmpty,
                    ),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SwitchListTile(
                            key: const Key('location-sharing-switch'),
                            dense: true,
                            title: const Text(LocationTab.toggleTitle),
                            subtitle: const Text(LocationTab.shareSubtitle),
                            value: sharing,
                            onChanged: actions.busy
                                ? null
                                : (on) {
                                    if (on) {
                                      unawaited(
                                        _confirmAndTurnOn(context, controller),
                                      );
                                    } else {
                                      unawaited(
                                        _turnSharingOff(
                                          ref,
                                          controller,
                                          baseId: baseId,
                                          key: _key,
                                          mounted: () => context.mounted,
                                        ),
                                      );
                                    }
                                  },
                          ),
                          SwitchListTile(
                            key: const Key('live-location-switch'),
                            dense: true,
                            title: const Text(LocationTab.liveTitle),
                            subtitle: const Text(LocationTab.liveSubtitle),
                            value: live,
                            onChanged: !sharing || actions.busy
                                ? null
                                : (on) {
                                    final session = ref.read(
                                      liveLocationControllerProvider.notifier,
                                    );
                                    if (on) {
                                      unawaited(
                                        session.turnOn(
                                          baseId: baseId,
                                          uid: me,
                                          baseName: baseName,
                                        ),
                                      );
                                    } else {
                                      unawaited(session.turnOff());
                                    }
                                  },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (rows.isNotEmpty)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: FilledButton.tonalIcon(
                    key: const Key('location-view-toggle'),
                    onPressed: () => ref
                            .read(locationViewProvider.notifier)
                            .state =
                        showStreet ? LocationView.globe : LocationView.street,
                    icon: Icon(
                      showStreet ? Icons.public : Icons.location_city,
                    ),
                    label: Text(
                      showStreet
                          ? LocationTab.globeLabel
                          : LocationTab.streetLabel,
                    ),
                  ),
                ),
              if (actions.busy)
                const Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: LinearProgressIndicator(),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              if (!sharing) {
                ref.invalidate(locationMembersProvider(baseId));
                return;
              }
              final sessionUntil =
                  ref.read(liveLocationControllerProvider).deadlineFor(baseId);
              await controller.refresh(
                liveUntil: sessionUntil ?? (live ? mine?.liveUntil : null),
              );
            },
            child: ListView(
              key: const Key('location-list'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                if (membersAsync.hasError)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.info_outline),
                    title: const Text(LocationTab.namesErrorCopy),
                    trailing: TextButton(
                      onPressed: () =>
                          ref.invalidate(locationMembersProvider(baseId)),
                      child: const Text(LocationTab.retryLabel),
                    ),
                  ),
                if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      LocationTab.nobodyCopy,
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  for (final row in rows)
                    LocationRowTile(
                      row: row,
                      onOpenMaps: () => unawaited(_openMaps(context, ref, row)),
                      onTap: () => _faceOnGlobe(ref, row),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmAndTurnOn(
    BuildContext context,
    LocationActionsController controller,
  ) async {
    final share = await showDialog<bool>(
      context: context,
      builder: (context) => ShareLocationDialog(baseName: baseName),
    );
    if (share == true) await controller.turnOn();
  }

  Future<void> _openMaps(
    BuildContext context,
    WidgetRef ref,
    LocationRow row,
  ) async {
    final opened = await ref.read(mapsLauncherProvider)(
      mapsSearchUri(lat: row.lat, lng: row.lng),
    );
    if (opened || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(LocationTab.mapsFailedCopy)),
    );
  }

  void _faceOnGlobe(WidgetRef ref, LocationRow row) {
    final focus = ref.read(locationGlobeFocusProvider.notifier);
    focus.state = (id: row.uid.value, seq: (focus.state?.seq ?? 0) + 1);
  }

  /// D5: only OS location problems offer settings. A rules denial is a
  /// plain failure snackbar.
  void _showNotice(BuildContext context, WidgetRef ref, LocationNotice notice) {
    if (notice.kind == LocationNoticeKind.queued) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text(LocationTab.queuedCopy)),
        );
      return;
    }
    final failure = notice.failure;
    final controller = ref.read(locationActionsProvider(_key).notifier);
    switch (failure) {
      case LocationServicesOffFailure():
        showFailureSnackBar(
          context,
          failure,
          onRetry: () => unawaited(openPhoneLocationSettings()),
          actionLabel: LocationTab.openSettingsLabel,
        );
      case LocationPermissionPermanentlyDeniedFailure():
        showFailureSnackBar(
          context,
          failure,
          onRetry: () => unawaited(openAppPermissionSettings()),
          actionLabel: LocationTab.openSettingsLabel,
        );
      case LocationPermissionFailure() || LocationFixUnavailableFailure():
        showFailureSnackBar(
          context,
          failure,
          onRetry: () => unawaited(controller.turnOn()),
          actionLabel: LocationTab.tryAgainLabel,
        );
      default:
        showFailureSnackBar(context, failure);
    }
  }
}

Future<void> _turnSharingOff(
  WidgetRef ref,
  LocationActionsController controller, {
  required BaseId baseId,
  required ({BaseId baseId, UserId uid}) key,
  required bool Function() mounted,
}) async {
  final before = ref.read(locationActionsProvider(key)).notice?.seq;
  ref.read(haltLiveLocationProvider)(baseId);
  await controller.turnOff();
  if (!mounted()) return;
  final notice = ref.read(locationActionsProvider(key)).notice;
  if (notice != null &&
      notice.seq != before &&
      notice.kind == LocationNoticeKind.failed) {
    ref.read(releaseLiveLocationProvider)(baseId);
  }
}

class _FeedError extends StatelessWidget {
  const _FeedError({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(LocationTab.feedErrorCopy),
            const SizedBox(height: 8),
            Text(userMessage(error), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onRetry,
              child: const Text(LocationTab.retryLabel),
            ),
          ],
        ),
      ),
    );
  }
}
