import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';

/// D4: a fix rougher than this shows "approx.".
const double kApproxAccuracyM = 100;

/// D7: rows and globe pins older than this are dimmed.
const Duration kStaleAfter = Duration(minutes: 60);

/// D3: the least time between automatic refreshes (resume or a base
/// change) for one base. Turning sharing on and pull-to-refresh skip it.
const Duration kAutoRefreshThrottle = Duration(minutes: 2);

/// How long to wait for a fresh fix before falling back (data layer).
const Duration kFixTimeLimit = Duration(seconds: 10);

/// The oldest last-known fix the data layer may fall back to.
const Duration kLastKnownMaxAge = Duration(minutes: 2);

bool isApproximate(MemberLocation location) =>
    location.accuracyM > kApproxAccuracyM;

/// Exactly [kStaleAfter] old is not stale yet.
bool isStale(MemberLocation location, {required DateTime now}) =>
    now.toUtc().difference(location.capturedAt.toUtc()) > kStaleAfter;

/// D8: [me] first, then everyone else newest first. Equal times sort by
/// uid so the order never flickers between snapshots.
List<MemberLocation> sortForDisplay(
  Iterable<MemberLocation> locations, {
  required UserId me,
}) {
  final sorted = locations.toList()
    ..sort((a, b) {
      final aMe = a.uid == me;
      final bMe = b.uid == me;
      if (aMe != bMe) return aMe ? -1 : 1;
      final byTime = b.capturedAt.compareTo(a.capturedAt);
      if (byTime != 0) return byTime;
      return a.uid.value.compareTo(b.uid.value);
    });
  return List<MemberLocation>.unmodifiable(sorted);
}
