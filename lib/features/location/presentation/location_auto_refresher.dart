import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/share_my_location.dart';

/// Refreshes the user's own location when MoonBase comes to the foreground
/// or the selected base changes (A2), at most once per [kAutoRefreshThrottle]
/// per base (D3).
///
/// The one automatic permission prompt is offered only while the Location
/// tab is visible. A refresh on another tab does not ask and does not use
/// up that prompt. Opening the Location tab may ask even inside the
/// throttle, so a refresh that already ran elsewhere does not delay it.
/// Later attempts do not ask. The device layer still skips the prompt when
/// permission is already granted or permanently denied.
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

  /// Consumed by the first sharing attempt that happens while the Location
  /// tab is visible. Permission is per device, so one ask covers every base.
  var _mayAskPermission = true;

  /// Returns whether an attempt was made. A failed attempt still counts
  /// toward the throttle, so a revoked permission can't cause a retry on
  /// every resume.
  ///
  /// [locationTabVisible] is the only path that may ask. When it is false
  /// the attempt still refreshes, but it leaves the one prompt unused.
  /// [isLive] skips the refresh: a live share writes on its own clock, and
  /// this refresh would replace the doc without `liveUntil`.
  /// [ignoreThrottle] is the one refresh from tapping an ask notification.
  Future<bool> maybeRefresh({
    required BaseId baseId,
    required UserId uid,
    required bool isSharing,
    required bool locationTabVisible,
    bool isLive = false,
    bool ignoreThrottle = false,
  }) async {
    if (!isSharing || isLive || _inFlight) return false;
    final now = _clock();
    final last = _lastAttempt[baseId];
    final throttled =
        last != null && now.difference(last) < kAutoRefreshThrottle;
    final ask = locationTabVisible && _mayAskPermission;
    if (throttled && !ask && !ignoreThrottle) return false;
    _lastAttempt[baseId] = now;
    _inFlight = true;
    if (ask) _mayAskPermission = false;
    try {
      await _share(
        ShareMyLocationParams(
          baseId: baseId,
          uid: uid,
          mayAskPermission: ask,
        ),
      );
    } finally {
      _inFlight = false;
    }
    return true;
  }
}
