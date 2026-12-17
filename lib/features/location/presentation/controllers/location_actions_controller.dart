import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/ask_location_update.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/share_my_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/stop_sharing_location.dart';

enum LocationNoticeKind {
  /// The write timed out but is queued on this phone (A3). Not an error.
  queued,

  /// A real failure, shown with its message. OS location failures also
  /// offer settings (D5); the widget decides that from the failure type.
  failed,
}

/// A one-shot message for the tab's snackbar. [seq] grows with every
/// notice, so the same failure twice still shows twice.
@immutable
class LocationNotice {
  const LocationNotice({
    required this.seq,
    required this.kind,
    required this.failure,
  });

  final int seq;
  final LocationNoticeKind kind;
  final Failure failure;
}

@immutable
class LocationActionsState {
  const LocationActionsState({this.busy = false, this.notice});

  final bool busy;
  final LocationNotice? notice;
}

/// The user's own actions on the Location tab: turn on, refresh, turn off.
///
/// Whether the user is sharing is never kept here. The toggle reads
/// `LocationFeed.isSharing` (A5), which the local write updates at once.
/// Success needs no message: the row appearing or leaving is the feedback.
class LocationActionsController extends StateNotifier<LocationActionsState> {
  LocationActionsController({
    required BaseId baseId,
    required UserId uid,
    required ShareMyLocation share,
    required StopSharingLocation stop,
  })  : _baseId = baseId,
        _uid = uid,
        _share = share,
        _stop = stop,
        super(const LocationActionsState());

  final BaseId _baseId;
  final UserId _uid;
  final ShareMyLocation _share;
  final StopSharingLocation _stop;
  var _seq = 0;

  /// After the confirmation. May show the OS permission prompt.
  Future<void> turnOn() => _run(
        () => _share(
          ShareMyLocationParams(
            baseId: _baseId,
            uid: _uid,
            mayAskPermission: true,
          ),
        ),
      );

  /// Pull-to-refresh. The user acted, so it may ask for permission too.
  ///
  /// [liveUntil] is written back when this phone is live, so the refresh
  /// cannot remove the deadline.
  Future<void> refresh({DateTime? liveUntil}) => _run(
        () => _share(
          ShareMyLocationParams(
            baseId: _baseId,
            uid: _uid,
            mayAskPermission: true,
            liveUntil: liveUntil,
          ),
        ),
      );

  /// No confirmation, no device call.
  Future<void> turnOff() => _run(
        () => _stop(StopSharingLocationParams(baseId: _baseId, uid: _uid)),
      );

  Future<void> _run<T>(Future<Either<Failure, T>> Function() action) async {
    if (state.busy) return;
    state = LocationActionsState(busy: true, notice: state.notice);
    final result = await action();
    if (!mounted) return;
    final notice = switch (result) {
      Left(:final value) => LocationNotice(
          seq: ++_seq,
          kind: value is NetworkTimeoutFailure
              ? LocationNoticeKind.queued
              : LocationNoticeKind.failed,
          failure: value,
        ),
      Right() => state.notice,
    };
    state = LocationActionsState(notice: notice);
  }
}

/// What the Location tab should do after a ping.
enum LocationAskResult {
  /// Another ping is already in flight. The tab does not snackbar.
  busy,

  /// The request doc was written.
  sent,

  /// Rules denied it and a recent request of mine already exists.
  /// The tab shows the cooldown, not a permission error.
  deniedRecent,

  /// Any other failure. The tab shows a plain retry snackbar.
  failed,
}

@immutable
class LocationAskState {
  const LocationAskState({this.busy = false, this.askedAt, this.holdUntil});

  final bool busy;

  /// Clock time of the last ask this phone sent. The request doc's server
  /// time replaces it once that write lands.
  final DateTime? askedAt;

  /// Keeps the button disabled after a denied ask whose request doc is
  /// already past the padded window on this clock. Null once that minute
  /// passes or a later ask succeeds.
  final DateTime? holdUntil;
}

/// The "Ping members" button. Sharing state stays on the feed.
class LocationAskController extends StateNotifier<LocationAskState> {
  LocationAskController({
    required BaseId baseId,
    required UserId uid,
    required AskLocationUpdate ask,
    required DateTime Function() now,
  })  : _baseId = baseId,
        _uid = uid,
        _ask = ask,
        _now = now,
        super(const LocationAskState());

  final BaseId _baseId;
  final UserId _uid;
  final AskLocationUpdate _ask;
  final DateTime Function() _now;

  /// [recentRequest] is true when this member's request doc is still
  /// recent. A permission denial then holds the cooldown instead of
  /// surfacing the rules error.
  Future<LocationAskResult> ask({required bool recentRequest}) async {
    if (state.busy) return LocationAskResult.busy;
    state = LocationAskState(
      busy: true,
      askedAt: state.askedAt,
      holdUntil: state.holdUntil,
    );
    final result = await _ask(
      AskLocationUpdateParams(baseId: _baseId, uid: _uid),
    );
    if (!mounted) return LocationAskResult.busy;
    switch (result) {
      case Left(:final value)
          when value is PermissionDeniedFailure && recentRequest:
        state = LocationAskState(
          askedAt: state.askedAt,
          holdUntil: _now().add(const Duration(minutes: 1)),
        );
        return LocationAskResult.deniedRecent;
      case Left():
        state = LocationAskState(
          askedAt: state.askedAt,
          holdUntil: state.holdUntil,
        );
        return LocationAskResult.failed;
      case Right():
        state = LocationAskState(askedAt: _now());
        return LocationAskResult.sent;
    }
  }
}
