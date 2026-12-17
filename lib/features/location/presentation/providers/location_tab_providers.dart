import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/debug/developer_settings.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base_member.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/location/data/platform/method_channel_live_location_service.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_request.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/call_notification_providers.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/clear_live_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/publish_location.dart';
import 'package:moonbase_skeleton/features/location/presentation/controllers/live_location_controller.dart';
import 'package:moonbase_skeleton/features/location/presentation/controllers/location_actions_controller.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_auto_refresher.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_providers.dart';

/// How often the "x ago" labels and dimming update while the tab is open.
const Duration kLocationLabelTick = Duration(seconds: 30);

final locationClockProvider =
    Provider<DateTime Function()>((ref) => () => DateTime.now().toUtc());

/// One subscription per base, shared by the tab and the live session.
final locationRequestsProvider =
    StreamProvider.autoDispose.family<List<LocationRequest>, BaseId>(
  (ref, baseId) =>
      ref.watch(watchLocationRequestsUseCaseProvider)(baseId: baseId),
);

/// One subscription per base, shared by the tab and the auto-refresher.
final baseLocationFeedProvider =
    StreamProvider.autoDispose.family<LocationFeed, BaseId>(
  (ref, baseId) => ref.watch(watchBaseLocationsUseCaseProvider)(baseId: baseId),
);

/// The base's members, read once per base (no members stream exists, as in
/// the ring sheet). Invalidate it to retry. Fails with the [Failure].
final locationMembersProvider =
    FutureProvider.autoDispose.family<List<BaseMember>, BaseId>(
  (ref, baseId) async {
    final result = await ref
        .read(baseRepositoryProvider)
        .listMembersForBase(baseId: baseId);
    return result.match((failure) => throw failure, (members) => members);
  },
);

/// Ticks every [kLocationLabelTick]. Read it with
/// `.valueOrNull ?? clock()`: the first value arrives a moment after build.
final locationNowProvider = StreamProvider.autoDispose<DateTime>((ref) async* {
  final clock = ref.watch(locationClockProvider);
  yield clock();
  yield* Stream<DateTime>.periodic(kLocationLabelTick, (_) => clock());
});

final locationActionsProvider = StateNotifierProvider.autoDispose.family<
    LocationActionsController,
    LocationActionsState,
    ({BaseId baseId, UserId uid})>(
  (ref, key) => LocationActionsController(
    baseId: key.baseId,
    uid: key.uid,
    share: ref.read(shareMyLocationUseCaseProvider),
    stop: ref.read(stopSharingLocationUseCaseProvider),
  ),
);

final locationAskProvider = StateNotifierProvider.autoDispose.family<
    LocationAskController, LocationAskState, ({BaseId baseId, UserId uid})>(
  (ref, key) => LocationAskController(
    baseId: key.baseId,
    uid: key.uid,
    ask: ref.read(askLocationUpdateUseCaseProvider),
    now: ref.read(locationClockProvider),
  ),
);

/// Session-wide, so the throttle survives leaving the tab.
final locationAutoRefresherProvider = Provider<LocationAutoRefresher>(
  (ref) => LocationAutoRefresher(
    share: ref.read(shareMyLocationUseCaseProvider),
    clock: ref.read(locationClockProvider),
  ),
);

/// One live share for the signed-in phone. The short timings apply only when
/// this is a debug build and the developer toggle is on, read when Live
/// turns on. A release build does not read the toggle.
final liveLocationControllerProvider =
    StateNotifierProvider<LiveLocationController, LiveLocationState>(
  (ref) => LiveLocationController(
    share: ref.read(shareMyLocationUseCaseProvider),
    publish: PublishLocation(ref.read(locationRepositoryProvider)),
    clear: ClearLiveLocation(ref.read(locationRepositoryProvider)),
    device: ref.read(deviceLocationProvider),
    service: MethodChannelLiveLocationService(
      onOpenLocation: () {
        ref.read(pendingHomeTabProvider.notifier).state = locationHomeTab;
      },
    ),
    now: ref.read(locationClockProvider),
    debugShort: () {
      if (!kDebugMode) return false;
      return ref.read(developerSettingsProvider).shortLiveLocation;
    },
  ),
);

/// Stops this phone's live share without a write. Leave and turning sharing
/// off delete the doc, which removes `liveUntil`.
final haltLiveLocationProvider = Provider<void Function(BaseId)>((ref) {
  return (baseId) =>
      ref.read(liveLocationControllerProvider.notifier).halt(baseId);
});

/// Clears that hold after a failed leave or share-off, so live can resume.
final releaseLiveLocationProvider = Provider<void Function(BaseId)>((ref) {
  return (baseId) =>
      ref.read(liveLocationControllerProvider.notifier).release(baseId);
});
