import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base_member.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/base_providers.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/presentation/controllers/location_actions_controller.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_auto_refresher.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_providers.dart';

/// How often the "x ago" labels and dimming update while the tab is open.
const Duration kLocationLabelTick = Duration(seconds: 30);

final locationClockProvider =
    Provider<DateTime Function()>((ref) => () => DateTime.now().toUtc());

/// One subscription per base, shared by the tab and the auto-refresher.
final baseLocationFeedProvider =
    StreamProvider.autoDispose.family<LocationFeed, BaseId>(
  (ref, baseId) =>
      ref.watch(watchBaseLocationsUseCaseProvider)(baseId: baseId),
);

/// The base's members, read once per base (no members stream exists, as in
/// the ring sheet). Invalidate it to retry. Fails with the [Failure].
final locationMembersProvider =
    FutureProvider.autoDispose.family<List<BaseMember>, BaseId>(
  (ref, baseId) async {
    final result =
        await ref.read(baseRepositoryProvider).listMembersForBase(baseId: baseId);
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

/// Session-wide, so the throttle survives leaving the tab.
final locationAutoRefresherProvider = Provider<LocationAutoRefresher>(
  (ref) => LocationAutoRefresher(
    share: ref.read(shareMyLocationUseCaseProvider),
    clock: ref.read(locationClockProvider),
  ),
);
