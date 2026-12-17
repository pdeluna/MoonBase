import 'dart:math' as math;

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';

/// D4: a fix rougher than this shows "approx.".
const double kApproxAccuracyM = 100;

/// D7: rows and globe pins older than this are dimmed.
const Duration kStaleAfter = Duration(minutes: 60);

/// D3: the least time between automatic refreshes (resume or a base
/// change) for one base. Turning sharing on, pull-to-refresh, and a tap
/// on "asked where everyone is" skip it once.
const Duration kAutoRefreshThrottle = Duration(minutes: 10);

/// Least time between "Ask everyone to update" writes for one member
/// of one base. The rules enforce the same window.
const Duration kLocationRequestCooldown = Duration(minutes: 5);

/// Extra wait on the phone past [kLocationRequestCooldown]. A clock a
/// little ahead of the server then does not ask again while the rule
/// would still deny the write.
const Duration kLocationAskClockPad = Duration(seconds: 30);

/// A permission-denied ask still shows the cooldown when my request doc
/// is newer than this. Older than this, the denial is a plain failure.
const Duration kLocationAskRecent = Duration(minutes: 6);

/// How long to wait for a fresh fix before falling back (data layer).
const Duration kFixTimeLimit = Duration(seconds: 10);

/// The oldest last-known fix that is used instead of starting GPS.
const Duration kLastKnownMaxAge = Duration(minutes: 2);

/// How long Live stays on after the last movement. Rules allow 5 extra
/// minutes of clock skew on top of this.
const Duration kLiveShareMax = Duration(hours: 2);

/// Least time between live-location writes after the first one.
const Duration kLiveShareWriteGap = Duration(minutes: 10);

/// Stillness window when the debug short-live toggle is on.
const Duration kLiveShareDebugDuration = Duration(minutes: 3);

/// Write gap when the debug short-live toggle is on.
const Duration kLiveShareDebugWriteGap = Duration(minutes: 1);

/// Live also stops this long after it was turned on, even if the phone
/// keeps moving.
const Duration kLiveShareHardCap = Duration(hours: 12);

/// Hard cap when the debug short-live toggle is on.
const Duration kLiveShareDebugCap = Duration(minutes: 10);

/// A fix farther than this from the anchor is movement. About 100 m of
/// accuracy jitter stays inside it.
const double kLiveMovementM = 250;

/// A live fix rougher than this is a cell-tower guess. It is not movement
/// and it does not replace the pin.
const double kLiveCoarseFixM = 500;

/// iOS distance filter. Android live fixes use a time interval instead.
const int kLiveDistanceFilterM = 100;

/// Write gap for a session that started with [debugShort].
Duration liveWriteGap({required bool debugShort}) =>
    debugShort ? kLiveShareDebugWriteGap : kLiveShareWriteGap;

/// Hard cap for a session that started with [debugShort].
Duration liveHardCap({required bool debugShort}) =>
    debugShort ? kLiveShareDebugCap : kLiveShareHardCap;

/// Metres between two fixes. Used to tell a real move from accuracy jitter.
double distanceMeters({
  required double fromLat,
  required double fromLng,
  required double toLat,
  required double toLng,
}) {
  const earthM = 6371000.0;
  double rad(double degrees) => degrees * math.pi / 180;
  final dLat = rad(toLat - fromLat);
  final dLng = rad(toLng - fromLng);
  final lat1 = rad(fromLat);
  final lat2 = rad(toLat);
  final h = math.pow(math.sin(dLat / 2), 2).toDouble() +
      math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLng / 2), 2);
  return 2 * earthM * math.asin(math.min(1, math.sqrt(h)));
}

/// True while [location.liveUntil] is still ahead of [now].
bool isLiveShare(MemberLocation location, {required DateTime now}) {
  final until = location.liveUntil;
  if (until == null) return false;
  return !liveShareExpired(now: now, liveUntil: until);
}

/// Deadline stored as `liveUntil`. [debugShort] is the debug toggle, read
/// when a session starts. A debug build with the toggle off uses the
/// release window.
DateTime liveUntilFor(DateTime now, {required bool debugShort}) =>
    now.toUtc().add(debugShort ? kLiveShareDebugDuration : kLiveShareMax);

/// The first write is always due. Later writes wait [gap], which is
/// [kLiveShareWriteGap] unless this session is on the short timings.
bool liveWriteDue({
  required DateTime now,
  DateTime? lastWriteAt,
  Duration gap = kLiveShareWriteGap,
}) {
  if (lastWriteAt == null) return true;
  return !now.toUtc().isBefore(lastWriteAt.toUtc().add(gap));
}

/// True once [now] has reached [liveUntil]. That instant is already expired.
bool liveShareExpired({required DateTime now, required DateTime liveUntil}) =>
    !now.toUtc().isBefore(liveUntil.toUtc());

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
