import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart'
    as bases;
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_request.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';

/// Keeps the live-location session aligned with this phone's location doc.
///
/// Lives in `HomeScreen`'s stack, like [LocationAutoRefreshHost], so the
/// deadline timer and the Android service outlast the Location tab.
class LiveLocationHost extends ConsumerWidget {
  const LiveLocationHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = ref.watch(bases.effectiveSelectedBaseProvider);
    final uid = ref.watch(currentUserIdProvider);
    if (base == null || uid == null || uid.isEmpty) {
      return const SizedBox.shrink();
    }
    final me = UserId(uid);
    ref.watch(baseLocationFeedProvider(base.id));
    ref.listen<AsyncValue<LocationFeed>>(
      baseLocationFeedProvider(base.id),
      (previous, next) {
        MemberLocation? mine;
        final feed = next.valueOrNull;
        if (feed != null) {
          for (final location in feed.locations) {
            if (location.uid == me) mine = location;
          }
        }
        ref.read(liveLocationControllerProvider.notifier).reconcile(
              baseId: base.id,
              uid: me,
              baseName: base.name,
              mine: mine,
            );
      },
    );
    ref.listen<AsyncValue<List<LocationRequest>>>(
      locationRequestsProvider(base.id),
      (previous, next) {
        final requests = next.valueOrNull;
        if (requests == null) return;
        final controller = ref.read(liveLocationControllerProvider.notifier);
        for (final request in requests) {
          unawaited(
            controller.answerRequest(
              requesterUid: request.requesterUid,
              requestedAt: request.requestedAt,
            ),
          );
        }
      },
    );
    return const SizedBox.shrink();
  }
}
