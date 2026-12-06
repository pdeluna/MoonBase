import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/share_my_location.dart';

/// Refreshes the user's own location when MoonBase comes to the foreground
/// or the selected base changes (A2), at most once per [kAutoRefreshThrottle]
/// per base (D3).
///
/// App-wide for the session, not tied to the Location tab. It never asks
/// for permission and never shows a message: if location was turned off
/// since, the attempt fails quietly and the row simply ages.
class LocationAutoRefresher {
  LocationAutoRefresher({
    required ShareMyLocation share,
    required DateTime Function() clock,
  })  : _share = share,
        _clock = clock;

  final ShareMyLocation _share;
  final DateTime Function() _clock;
  final _lastAttempt = <BaseId, DateTime>{};
  var _inFlight = false;

  /// Returns whether an attempt was made. A failed attempt still counts
  /// toward the throttle, so a revoked permission can't cause a retry on
  /// every resume.
  Future<bool> maybeRefresh({
    required BaseId baseId,
    required UserId uid,
    required bool isSharing,
  }) async {
    if (!isSharing || _inFlight) return false;
    final now = _clock();
    final last = _lastAttempt[baseId];
    if (last != null && now.difference(last) < kAutoRefreshThrottle) {
      return false;
    }
    _lastAttempt[baseId] = now;
    _inFlight = true;
    try {
      await _share(
        ShareMyLocationParams(
          baseId: baseId,
          uid: uid,
          mayAskPermission: false,
        ),
      );
    } finally {
      _inFlight = false;
    }
    return true;
  }
}
