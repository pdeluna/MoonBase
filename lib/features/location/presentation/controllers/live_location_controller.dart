import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/domain/live_alarm.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/device_location.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/live_location_foreground_service.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/clear_live_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/publish_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/share_my_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/stop_sharing_location.dart';
import 'package:moonbase_skeleton/features/location/presentation/controllers/location_actions_controller.dart';
import 'package:moonbase_skeleton/features/location/presentation/live_location_copy.dart';

/// Whether this phone is currently publishing live location for one base.
@immutable
class LiveLocationState {
  const LiveLocationState({
    this.busy = false,
    this.baseId,
    this.liveUntil,
    this.notice,
  });

  final bool busy;
  final BaseId? baseId;

  /// The deadline this phone is running. Null when live sharing is off.
  final DateTime? liveUntil;
  final LocationNotice? notice;

  bool isOnFor(BaseId id) => baseId == id && liveUntil != null;

  DateTime? deadlineFor(BaseId id) => baseId == id ? liveUntil : null;
}

/// One live share. [liveUntil] on the location doc is the deadline.
///
/// Live sharing starts only from [turnOn]. The first write happens
/// immediately. Later writes wait [kLiveShareWriteGap]. The alarm calls
/// stop at [liveUntil]. Stop removes the field and leaves the location doc,
/// except [halt], which only stops this phone because the caller is about
/// to delete the doc. Opening the app does not resume: a future [liveUntil]
/// with no session on this phone is cleared the same way as Stop.
class LiveLocationController extends StateNotifier<LiveLocationState> {
  LiveLocationController({
    required ShareMyLocation share,
    required PublishLocation publish,
    required ClearLiveLocation clear,
    required DeviceLocation device,
    required LiveLocationForegroundService service,
    required DateTime Function() now,
    required bool Function() debugShort,
    LiveAlarm? alarm,
  })  : _share = share,
        _publish = publish,
        _clear = clear,
        _device = device,
        _service = service,
        _now = now,
        _debugShort = debugShort,
        _alarm = alarm ?? TimerLiveAlarm(),
        super(const LiveLocationState()) {
    service.listenForStop(() => unawaited(turnOff()));
  }

  final ShareMyLocation _share;
  final PublishLocation _publish;
  final ClearLiveLocation _clear;
  final DeviceLocation _device;
  final LiveLocationForegroundService _service;
  final DateTime Function() _now;

  /// Read when [turnOn] starts. A later change does not affect this session.
  final bool Function() _debugShort;
  bool _sessionShort = false;
  final LiveAlarm _alarm;

  UserId? _uid;
  DateTime? _lastWriteAt;
  StreamSubscription<DeviceFix>? _fixes;
  var _seq = 0;
  var _stopping = false;
  DateTime? _expiredCleared;

  /// The deadline we just removed. A feed that still shows it must not
  /// start live sharing again.
  BaseId? _holdBase;
  DateTime? _holdUntil;

  /// Drops the hold from [halt] so a failed leave or share-off can clear a
  /// leftover deadline. It does not start a session.
  void release(BaseId baseId) {
    if (_holdBase != baseId) return;
    _holdBase = null;
    _holdUntil = null;
  }

  /// Starts live sharing. The deadline is [kLiveShareMax], or
  /// [kLiveShareDebugDuration] when [debugShort] returns true at this call.
  /// That value stays on the session if the toggle changes later.
  Future<Either<Failure, void>> turnOn({
    required BaseId baseId,
    required UserId uid,
    required String baseName,
  }) async {
    if (state.busy || state.isOnFor(baseId)) return const Right(null);
    if (state.liveUntil != null) await turnOff();
    if (!mounted) return const Right(null);
    _sessionShort = _debugShort();
    final until = liveUntilFor(_now(), debugShort: _sessionShort);
    // The local snapshot of this write can arrive before the future
    // completes. Hold it so reconcile does not clear it as a leftover.
    state = LiveLocationState(busy: true, notice: state.notice);
    _holdBase = baseId;
    _holdUntil = until;
    final result = await _share(
      ShareMyLocationParams(
        baseId: baseId,
        uid: uid,
        mayAskPermission: true,
        liveUntil: until,
      ),
    );
    if (!mounted) return result;
    if (result.isLeft) {
      if (_holdBase == baseId) {
        _holdBase = null;
        _holdUntil = null;
      }
      _fail(_failure(result));
      return result;
    }
    _begin(
      baseId: baseId,
      uid: uid,
      baseName: baseName,
      until: until,
      wroteAt: _now(),
    );
    return const Right(null);
  }

  /// Removes `liveUntil` and stops this phone. Sharing stays on.
  Future<void> turnOff() async {
    if (_stopping) return;
    final baseId = state.baseId ?? _holdBase;
    final uid = _uid;
    final until = state.liveUntil;
    if (baseId == null || uid == null) {
      _haltLocal();
      return;
    }
    _stopping = true;
    _holdBase = baseId;
    _holdUntil = until;
    _haltLocal();
    final result = await _clear(
      StopSharingLocationParams(baseId: baseId, uid: uid),
    );
    _stopping = false;
    if (!mounted) return;
    if (result.isLeft) {
      if (state.liveUntil == null) {
        _holdBase = null;
        _holdUntil = null;
      }
      _fail(_failure(result));
    }
  }

  /// Stops this phone without a write. Leave and turning sharing off delete
  /// the doc, which removes `liveUntil`.
  void halt(BaseId baseId) {
    if (state.baseId != baseId) return;
    _holdBase = baseId;
    _holdUntil = state.liveUntil;
    _haltLocal();
  }

  /// Sign-out. Clears `liveUntil` while the user is still signed in.
  Future<void> stopForSignOut() => turnOff();

  /// Keeps a running session aligned with the doc. A future [liveUntil]
  /// with no session on this phone is cleared. Nothing here starts GPS
  /// or the notification.
  void reconcile({
    required BaseId baseId,
    required UserId uid,
    required String baseName,
    required MemberLocation? mine,
  }) {
    if (_holdBase == baseId) {
      final until = mine?.liveUntil;
      final held = until != null &&
          _holdUntil != null &&
          until.toUtc().isAtSameMomentAs(_holdUntil!.toUtc()) &&
          isLiveShare(mine!, now: _now());
      if (held) return;
      // turnOn is still writing this deadline. A snapshot that does not
      // show it yet must not drop the hold.
      if (state.busy) return;
      _holdBase = null;
      _holdUntil = null;
    }
    if (mine != null &&
        mine.liveUntil != null &&
        !isLiveShare(mine, now: _now())) {
      if (state.baseId == baseId) {
        unawaited(turnOff());
      } else if (_expiredCleared != mine.liveUntil) {
        _expiredCleared = mine.liveUntil;
        unawaited(_clear(StopSharingLocationParams(baseId: baseId, uid: uid)));
      }
      return;
    }
    if (mine == null || !isLiveShare(mine, now: _now())) {
      if (state.baseId == baseId) unawaited(turnOff());
      return;
    }
    if (state.isOnFor(baseId)) return;
    if (state.liveUntil != null) return;
    final until = mine.liveUntil!;
    _holdBase = baseId;
    _holdUntil = until;
    unawaited(_clearLeftover(baseId, uid));
  }

  /// Same write as [turnOff], without a local session to stop.
  Future<void> _clearLeftover(BaseId baseId, UserId uid) async {
    final result = await _clear(
      StopSharingLocationParams(baseId: baseId, uid: uid),
    );
    if (!mounted) return;
    if (result.isLeft && state.liveUntil == null && _holdBase == baseId) {
      _holdBase = null;
      _holdUntil = null;
      _fail(_failure(result));
    }
  }

  void _begin({
    required BaseId baseId,
    required UserId uid,
    required String baseName,
    required DateTime until,
    required DateTime wroteAt,
  }) {
    _uid = uid;
    _lastWriteAt = wroteAt;
    _holdBase = null;
    _holdUntil = null;
    state = LiveLocationState(baseId: baseId, liveUntil: until);
    unawaited(
      _service.start(
        text: liveNotificationText(baseName: baseName, liveUntil: until),
      ),
    );
    _fixes?.cancel();
    _fixes = _device.watchFixes().listen(
          (fix) => unawaited(_onFix(fix)),
          onError: (Object _) {},
        );
    _arm(until);
  }

  void _arm(DateTime until) {
    final delay = until.difference(_now());
    if (delay <= Duration.zero) {
      unawaited(turnOff());
      return;
    }
    _alarm.schedule(delay, () => unawaited(turnOff()));
  }

  Future<void> _onFix(DeviceFix fix) async {
    final baseId = state.baseId;
    final uid = _uid;
    final until = state.liveUntil;
    if (baseId == null || uid == null || until == null) return;
    if (liveShareExpired(now: _now(), liveUntil: until)) {
      await turnOff();
      return;
    }
    if (!liveWriteDue(now: _now(), lastWriteAt: _lastWriteAt)) return;
    final result = await _publish(
      PublishLocationParams(
        baseId: baseId,
        uid: uid,
        fix: fix,
        liveUntil: until,
      ),
    );
    if (!mounted || state.baseId != baseId) return;
    if (result.isRight) {
      _lastWriteAt = _now();
      return;
    }
    _fail(_failure(result));
  }

  Failure _failure(Either<Failure, void> result) => result.fold(
      (failure) => failure, (_) => throw StateError('expected Left'));

  void _haltLocal() {
    _fixes?.cancel();
    _fixes = null;
    _alarm.cancel();
    unawaited(_service.stop());
    _lastWriteAt = null;
    _uid = null;
    if (!mounted) return;
    state = LiveLocationState(notice: state.notice);
  }

  void _fail(Failure failure) {
    state = LiveLocationState(
      baseId: state.baseId,
      liveUntil: state.liveUntil,
      notice: LocationNotice(
        seq: ++_seq,
        kind: failure is NetworkTimeoutFailure
            ? LocationNoticeKind.queued
            : LocationNoticeKind.failed,
        failure: failure,
      ),
    );
  }

  @override
  void dispose() {
    _fixes?.cancel();
    _alarm.cancel();
    super.dispose();
  }
}
