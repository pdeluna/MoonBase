import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/platform_settings.dart';
import 'package:moonbase_skeleton/core/presentation/failure_presenter.dart';
import 'package:moonbase_skeleton/core/presentation/failure_snackbar.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart'
    as bases;
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_providers.dart';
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
import 'package:moonbase_skeleton/features/location/presentation/providers/location_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_view_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/place_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/street/location_street_map.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/cached_locations_banner.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/location_row_tile.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/share_location_dialog.dart';

/// Off, sharing on open, or live. The Location tab's one control.
enum LocationShareMode { off, sharing, live }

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
  static const offLabel = 'Off';
  static const sharingLabel = 'Sharing';
  static const liveLabel = 'Live';
  static const sharingHelper = 'Updates when you open MoonBase';
  static const liveHelper = 'Every 10 min · turns off after 2 h still';
  static const infoLabel = 'About location sharing';
  static const sheetTitle = 'Location sharing';

  static String offHelper(String baseName) => 'Not sharing in $baseName';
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
  static const sendToChatLabel = 'Send my location to chat';
  static const sendButtonLabel = '📍';
  static const pingMembersLabel = '📣 Ping members';
  static const pingTooltip = 'Ask sharing members to update their location';
  static const pingFailedCopy =
      "Couldn't ping right now. Try again in a minute.";

  /// "Pinged 3 members".
  static String pingedLabel(int count) => 'Pinged $count members';

  /// "📣 N min" until [askedAt] plus the server cooldown and the clock pad.
  /// At least one minute.
  static String pingCooldownLabel({
    required DateTime askedAt,
    required DateTime now,
  }) {
    final until = askedAt.add(kLocationRequestCooldown + kLocationAskClockPad);
    return _minutesLabel(until.difference(now));
  }

  /// "📣 N min" until [until]. At least one minute.
  static String pingHoldLabel({
    required DateTime until,
    required DateTime now,
  }) =>
      _minutesLabel(until.difference(now));

  static String _minutesLabel(Duration remaining) {
    if (remaining.isNegative) remaining = Duration.zero;
    var mins = remaining.inMinutes;
    if (remaining.inSeconds.remainder(60) != 0) mins += 1;
    if (mins < 1) mins = 1;
    return '📣 $mins min';
  }

  static const sendToChatButton = 'Send';
  static const sharedLocationText = '📍 Shared a location';

  static String nearPlace(String place) => '📍 Near $place';

  static String sendToChatPrompt(String baseName) =>
      'Send your location to $baseName?';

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
    return _ClearSharedPoint(
      child: _LocationBody(
        key: ValueKey(base.id.value),
        baseId: base.id,
        baseName: base.name,
        me: UserId(uid),
      ),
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

    final liveSession = ref.watch(liveLocationControllerProvider);
    final busy = actions.busy || liveSession.busy;
    final pingBusy = ref.watch(locationPingBusyProvider);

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
    var others = 0;
    for (final location in feed.locations) {
      if (location.uid != me) others++;
    }
    final ask = ref.watch(locationAskProvider(_key));
    DateTime? serverAskedAt;
    final requests = ref.watch(locationRequestsProvider(baseId)).valueOrNull;
    if (requests != null) {
      for (final request in requests) {
        if (request.requesterUid == me) serverAskedAt = request.requestedAt;
      }
    }
    final DateTime? pendingAsk = serverAskedAt ?? ask.askedAt;
    final unlock = kLocationRequestCooldown + kLocationAskClockPad;
    final serverCooling =
        pendingAsk != null && now.difference(pendingAsk) < unlock;
    final holdUntil = ask.holdUntil;
    final held = holdUntil != null && now.isBefore(holdUntil);
    final cooling = serverCooling || held;
    final recentRequest = serverAskedAt != null &&
        now.difference(serverAskedAt) < kLocationAskRecent;
    final String pingText;
    if (!cooling) {
      pingText = LocationTab.pingMembersLabel;
    } else if (serverCooling) {
      pingText = LocationTab.pingCooldownLabel(askedAt: pendingAsk, now: now);
    } else {
      pingText = LocationTab.pingHoldLabel(until: holdUntil ?? now, now: now);
    }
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
    final shared = ref.watch(sharedMapPointProvider);
    if (shared != null && view != LocationView.street) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        if (ref.read(sharedMapPointProvider) == null) return;
        ref.read(locationViewProvider.notifier).state = LocationView.street;
      });
    }
    final showStreet =
        view == LocationView.street && (rows.isNotEmpty || shared != null);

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
                    ? LocationStreetMap(rows: rows, shared: shared)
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
                    _ShareControl(
                      mode: live
                          ? LocationShareMode.live
                          : sharing
                              ? LocationShareMode.sharing
                              : LocationShareMode.off,
                      helper: live
                          ? LocationTab.liveHelper
                          : sharing
                              ? LocationTab.sharingHelper
                              : LocationTab.offHelper(baseName),
                      busy: busy,
                      onSelected: (next) => unawaited(
                        _select(
                          context,
                          ref,
                          controller,
                          next,
                          sharing: sharing,
                          live: live,
                        ),
                      ),
                      onInfo: () => _showShareInfo(context),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Row(
                  children: [
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Tooltip(
                                message: LocationTab.sendToChatLabel,
                                child: FilledButton.tonal(
                                  key: const Key('location-send-to-chat'),
                                  onPressed: pingBusy
                                      ? null
                                      : () => unawaited(
                                            _sendToChat(context, ref),
                                          ),
                                  child: pingBusy
                                      ? const SizedBox(
                                          key: Key(
                                            'location-send-to-chat-busy',
                                          ),
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Text(
                                          LocationTab.sendButtonLabel,
                                        ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Tooltip(
                                message: LocationTab.pingTooltip,
                                child: FilledButton.tonal(
                                  key: const Key('location-ask-everyone'),
                                  onPressed: ask.busy || cooling
                                      ? null
                                      : () => unawaited(
                                            _pingMembers(
                                              context,
                                              ref,
                                              others: others,
                                              recentRequest: recentRequest,
                                            ),
                                          ),
                                  child: ask.busy
                                      ? const SizedBox(
                                          key: Key('location-ask-busy'),
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(
                                          pingText,
                                          key: cooling
                                              ? const Key(
                                                  'location-ask-cooldown',
                                                )
                                              : null,
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (rows.isNotEmpty || shared != null)
                      FilledButton.tonalIcon(
                        key: const Key('location-view-toggle'),
                        onPressed: () =>
                            ref.read(locationViewProvider.notifier).state =
                                showStreet
                                    ? LocationView.globe
                                    : LocationView.street,
                        icon: Icon(
                          showStreet ? Icons.public : Icons.location_city,
                        ),
                        label: Text(
                          showStreet
                              ? LocationTab.globeLabel
                              : LocationTab.streetLabel,
                        ),
                      ),
                  ],
                ),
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

  Future<void> _select(
    BuildContext context,
    WidgetRef ref,
    LocationActionsController controller,
    LocationShareMode next, {
    required bool sharing,
    required bool live,
  }) async {
    final session = ref.read(liveLocationControllerProvider.notifier);
    if (next == LocationShareMode.off) {
      await _turnSharingOff(
        ref,
        controller,
        baseId: baseId,
        key: _key,
        mounted: () => context.mounted,
      );
      return;
    }
    if (next == LocationShareMode.sharing) {
      if (live) {
        await session.turnOff();
        return;
      }
      await _confirmAndTurnOn(context, ref, controller);
      return;
    }
    if (!sharing) {
      final started = await _confirmAndTurnOn(context, ref, controller);
      if (!started || !context.mounted) return;
    }
    await session.turnOn(
      baseId: baseId,
      uid: me,
      baseName: baseName,
    );
  }

  /// True when sharing is on, or the write was saved on this phone.
  /// A failed share does not start Live.
  Future<bool> _confirmAndTurnOn(
    BuildContext context,
    WidgetRef ref,
    LocationActionsController controller,
  ) async {
    final share = await showDialog<bool>(
      context: context,
      builder: (context) => ShareLocationDialog(baseName: baseName),
    );
    if (share != true || !context.mounted) return false;
    final before = ref.read(locationActionsProvider(_key)).notice?.seq;
    await controller.turnOn();
    if (!context.mounted) return false;
    final notice = ref.read(locationActionsProvider(_key)).notice;
    final failed = notice != null &&
        notice.seq != before &&
        notice.kind == LocationNoticeKind.failed;
    return !failed;
  }

  void _showShareInfo(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => const _ShareInfoSheet(),
    );
  }

  /// Writes a location request. Success says how many other sharers were
  /// pinged. A rules denial while my own request is still recent shows the
  /// cooldown instead of a permission error.
  Future<void> _pingMembers(
    BuildContext context,
    WidgetRef ref, {
    required int others,
    required bool recentRequest,
  }) async {
    final result = await ref
        .read(locationAskProvider(_key).notifier)
        .ask(recentRequest: recentRequest);
    if (!context.mounted) return;
    switch (result) {
      case LocationAskResult.sent:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(LocationTab.pingedLabel(others))),
          );
      case LocationAskResult.deniedRecent:
      case LocationAskResult.busy:
        break;
      case LocationAskResult.failed:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text(LocationTab.pingFailedCopy)),
          );
    }
  }

  /// One fix, then a chat message. Sharing can be off. Cancel asks for nothing.
  Future<void> _sendToChat(BuildContext context, WidgetRef ref) async {
    final send = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => _SendToChatSheet(baseName: baseName),
    );
    if (send != true || !context.mounted) return;
    ref.read(locationPingBusyProvider.notifier).state = true;
    final fix = await ref
        .read(deviceLocationProvider)
        .currentFix(mayAskPermission: true);
    if (!context.mounted) {
      ref.read(locationPingBusyProvider.notifier).state = false;
      return;
    }
    switch (fix) {
      case Left(:final value):
        ref.read(locationPingBusyProvider.notifier).state = false;
        showFailureSnackBar(context, value);
      case Right(:final value):
        final places = ref.read(placeIndexProvider).valueOrNull;
        final place = places?.nearest(value.lat, value.lng);
        final text = place == null
            ? LocationTab.sharedLocationText
            : LocationTab.nearPlace(place);
        final sent = await ref.read(sendMessageUseCaseProvider)(
          SendMessageParams(
            baseId: baseId,
            userId: me,
            content: text,
            location: ChatLocation(
              lat: value.lat,
              lng: value.lng,
              accuracyM: value.accuracyM,
              capturedAt: value.capturedAt,
            ),
          ),
        );
        ref.read(locationPingBusyProvider.notifier).state = false;
        if (!context.mounted) return;
        sent.match((failure) => showFailureSnackBar(context, failure), (_) {});
    }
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

class _ShareControl extends StatelessWidget {
  const _ShareControl({
    required this.mode,
    required this.helper,
    required this.busy,
    required this.onSelected,
    required this.onInfo,
  });

  final LocationShareMode mode;
  final String helper;
  final bool busy;
  final ValueChanged<LocationShareMode> onSelected;
  final VoidCallback onInfo;

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );
    return Card(
      key: const Key('location-share-card'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<LocationShareMode>(
                    key: const Key('location-share-mode'),
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      minimumSize: WidgetStatePropertyAll(Size(0, 32)),
                    ),
                    segments: const [
                      ButtonSegment(
                        value: LocationShareMode.off,
                        label: Text(
                          LocationTab.offLabel,
                          key: Key('location-mode-off'),
                        ),
                      ),
                      ButtonSegment(
                        value: LocationShareMode.sharing,
                        label: Text(
                          LocationTab.sharingLabel,
                          key: Key('location-mode-sharing'),
                        ),
                      ),
                      ButtonSegment(
                        value: LocationShareMode.live,
                        label: Text(
                          LocationTab.liveLabel,
                          key: Key('location-mode-live'),
                        ),
                      ),
                    ],
                    selected: {mode},
                    onSelectionChanged:
                        busy ? null : (next) => onSelected(next.first),
                  ),
                ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: SizedBox(
                      key: Key('location-share-busy'),
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                IconButton(
                  key: const Key('location-share-info'),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 32,
                  ),
                  tooltip: LocationTab.infoLabel,
                  onPressed: onInfo,
                  icon: const Icon(Icons.info_outline, size: 18),
                ),
              ],
            ),
            Text(
              helper,
              key: const Key('location-share-helper'),
              style: label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _ShareInfoSheet extends StatelessWidget {
  const _ShareInfoSheet();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.bodyMedium;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              LocationTab.sheetTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Text(LocationTab.toggleTitle, style: text),
            const SizedBox(height: 4),
            Text(LocationTab.shareSubtitle, style: text),
            const SizedBox(height: 12),
            Text(LocationTab.liveTitle, style: text),
            const SizedBox(height: 4),
            Text(LocationTab.liveSubtitle, style: text),
          ],
        ),
      ),
    );
  }
}

class _SendToChatSheet extends StatelessWidget {
  const _SendToChatSheet({required this.baseName});

  final String baseName;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              LocationTab.sendToChatPrompt(baseName),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text(LocationTab.sendToChatButton),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text(ShareLocationDialog.cancelLabel),
            ),
          ],
        ),
      ),
    );
  }
}

/// Drops a chat pin when the Location tab closes, so the next open starts
/// on the globe.
class _ClearSharedPoint extends ConsumerStatefulWidget {
  const _ClearSharedPoint({required this.child});

  final Widget child;

  @override
  ConsumerState<_ClearSharedPoint> createState() => _ClearSharedPointState();
}

class _ClearSharedPointState extends ConsumerState<_ClearSharedPoint> {
  StateController<SharedMapPoint?>? _point;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Captured here: ref is unusable once dispose runs.
    _point ??= ref.read(sharedMapPointProvider.notifier);
  }

  @override
  void dispose() {
    _point?.state = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
