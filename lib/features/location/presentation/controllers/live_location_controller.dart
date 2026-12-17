import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/domain/failures/location_failures.dart';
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

/// One live share. [liveUntil] on the location doc is the deadline, reset
/// when this phone moves more than [kLiveMovementM]. A fix rougher than
/// [kLiveCoarseFixM] is dropped: no anchor change, no deadline change, and
/// no write, even when a write is already due.
///
/// Live sharing starts only from [turnOn]. The first write happens
/// immediately. A later position or a new deadline waits [kLiveShareWriteGap],
/// and a timer writes it when that gap elapses. A move whose stored
/// deadline would lapse before the next allowed write is written at once,
/// and that write drops any position still waiting for the gap.
/// A second timer stops at [liveUntil], or at the hard cap if that comes
/// first. Stop removes the field and leaves the location doc, except
/// [halt], which only stops this phone because the caller is about to
/// delete the doc. Opening the app does not resume: a future [liveUntil]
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
    LiveAlarm? flushAlarm,
  })  : _share = share,
        _publish = publish,
        _clear = clear,
        _device = device,
        _service = service,
        _now = now,
        _debugShort = debugShort,
        _alarm = alarm ?? TimerLiveAlarm(),
        _flushAlarm = flushAlarm ?? TimerLiveAlarm(),
        super(const LiveLocationState()) {
    service.listenForStop(
      () => unawaited(turnOff()),
      onStartFailed: () {
        if (state.liveUntil == null) return;
        _fail(const LiveLocationStartFailure());
        unawaited(turnOff());
      },
      onNotificationsBlocked: () {
        if (state.liveUntil == null) return;
        _fail(const LiveLocationNotificationsFailure());
      },
    );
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
  final LiveAlarm _flushAlarm;

  UserId? _uid;
  DateTime? _lastWriteAt;
  DateTime? _startedAt;
  DateTime? _writtenUntil;
  DeviceFix? _anchor;
  DeviceFix? _pendingFix;
  DateTime? _pendingUntil;
  StreamSubscription<DeviceFix>? _fixes;
  final _answered = <String>{};
  var _seq = 0;
  var _stopping = false;
  DateTime? _expiredCleared;

  /// The deadline we just removed. A feed that still shows it must not
  /// start live sharing again.
  BaseId? _holdBase;
  DateTime? _holdUntil;

  /// One fresh fix for an ask that arrived after this session started.
  ///
  /// Writes immediately, past [kLiveShareWriteGap]. The same ask is handled
  /// once. A coarse fix writes nothing. Asks from this phone are ignored.
  Future<void> answerRequest({
    required UserId requesterUid,
    required DateTime requestedAt,
  }) async {
    final uid = _uid;
    final started = _startedAt;
    if (uid == null || started == null || state.liveUntil == null) return;
    if (requesterUid == uid) return;
    if (!requestedAt.isAfter(started)) return;
    final key =
        '${requesterUid.value}|${requestedAt.toUtc().millisecondsSinceEpoch}';
    if (!_answered.add(key)) return;
    await _publishFresh();
  }

  /// One fresh fix from a tapped "asked where everyone is" notification.
  ///
  /// Same write as [answerRequest], with no ask to dedupe. A coarse fix
  /// writes nothing.
  Future<void> refreshNow() => _publishFresh();

  Future<void> _publishFresh() async {
    if (_uid == null || state.liveUntil == null) return;
    final result = await _device.currentFix(mayAskPermission: false);
    if (!mounted || _uid == null || state.liveUntil == null) return;
    final DeviceFix? fix = switch (result) {
      Left() => null,
      Right(:final value) => value,
    };
    if (fix == null || fix.accuracyM > kLiveCoarseFixM) return;
    var deadline = state.liveUntil!;
    final anchor = _anchor;
    final baseId = state.baseId;
    if (anchor != null && _moved(anchor, fix)) {
      _anchor = fix;
      deadline = liveUntilFor(_now(), debugShort: _sessionShort);
      state = LiveLocationState(
        baseId: baseId,
        liveUntil: deadline,
        notice: state.notice,
      );
      _arm();
    }
    _pendingFix = null;
    _pendingUntil = null;
    _flushAlarm.cancel();
    await _write(fix, deadline);
  }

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
    if (!mounted) {
      return switch (result) {
        Left(:final value) => Left(value),
        Right() => const Right(null),
      };
    }
    switch (result) {
      case Left():
        if (_holdBase == baseId) {
          _holdBase = null;
          _holdUntil = null;
        }
        _fail(_failure(result));
        return result;
      case Right(:final value):
        _begin(
          baseId: baseId,
          uid: uid,
          baseName: baseName,
          until: until,
          wroteAt: _now(),
          anchor: value,
        );
        return const Right(null);
    }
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
    required DeviceFix anchor,
  }) {
    _uid = uid;
    _lastWriteAt = wroteAt;
    _startedAt = wroteAt;
    _writtenUntil = until;
    _anchor = anchor;
    _pendingFix = null;
    _pendingUntil = null;
    _holdBase = null;
    _holdUntil = null;
    state = LiveLocationState(baseId: baseId, liveUntil: until);
    unawaited(
      _service.start(
        title: liveNotificationTitle(baseName),
        body: liveNotificationBody(debugShort: _sessionShort),
      ),
    );
    _fixes?.cancel();
    _fixes = _device
        .watchFixes(interval: liveWriteGap(debugShort: _sessionShort))
        .listen(
          (fix) => unawaited(_onFix(fix)),
          onError: (Object _) {},
        );
    _arm();
  }

  /// Stops at the earlier of [LiveLocationState.liveUntil] and the hard cap.
  /// Both this timer and the flush timer can fail to run while iOS has
  /// suspended the app.
  void _arm() {
    final until = state.liveUntil;
    final started = _startedAt;
    if (until == null || started == null) return;
    final capAt = started.add(liveHardCap(debugShort: _sessionShort));
    final stopAt = until.isBefore(capAt) ? until : capAt;
    final delay = stopAt.difference(_now());
    if (delay <= Duration.zero) {
      unawaited(_expire(_stopKind(capAt)));
      return;
    }
    _alarm.schedule(delay, () => unawaited(_expire(_stopKind(capAt))));
  }

  LiveStopKind _stopKind(DateTime capAt) =>
      _now().isBefore(capAt) ? LiveStopKind.still : LiveStopKind.cap;

  /// Live ended because the phone stayed still or the cap was reached.
  /// Stop, sharing off, leave, and sign-out do not come through here.
  Future<void> _expire(LiveStopKind kind) async {
    if (_stopping || state.liveUntil == null) return;
    await _service.showStopped(
      title: liveStoppedTitle,
      body: liveStoppedBody(kind: kind, debugShort: _sessionShort),
    );
    await turnOff();
  }

  Future<void> _onFix(DeviceFix fix) async {
    final baseId = state.baseId;
    final uid = _uid;
    final until = state.liveUntil;
    final started = _startedAt;
    if (baseId == null || uid == null || until == null || started == null) {
      return;
    }
    final capAt = started.add(liveHardCap(debugShort: _sessionShort));
    if (!_now().isBefore(capAt)) {
      await _expire(LiveStopKind.cap);
      return;
    }
    if (liveShareExpired(now: _now(), liveUntil: until)) {
      await _expire(LiveStopKind.still);
      return;
    }
    if (fix.accuracyM > kLiveCoarseFixM) return;
    var deadline = until;
    final anchor = _anchor;
    if (anchor != null && _moved(anchor, fix)) {
      _anchor = fix;
      deadline = liveUntilFor(_now(), debugShort: _sessionShort);
      state = LiveLocationState(
        baseId: baseId,
        liveUntil: deadline,
        notice: state.notice,
      );
      _arm();
      final nextAllowed =
          (_lastWriteAt ?? _now()).add(liveWriteGap(debugShort: _sessionShort));
      final stored = _writtenUntil;
      if (stored != null && !stored.isAfter(nextAllowed)) {
        _pendingFix = null;
        _pendingUntil = null;
        _flushAlarm.cancel();
        await _write(fix, deadline);
        return;
      }
    }
    _queue(fix, deadline);
  }

  bool _moved(DeviceFix anchor, DeviceFix fix) =>
      distanceMeters(
        fromLat: anchor.lat,
        fromLng: anchor.lng,
        toLat: fix.lat,
        toLng: fix.lng,
      ) >
      kLiveMovementM;

  /// Holds the newest unsent position and deadline, and writes them when
  /// the gap elapses even if no further fix arrives.
  void _queue(DeviceFix fix, DateTime until) {
    _pendingFix = fix;
    _pendingUntil = until;
    final gap = liveWriteGap(debugShort: _sessionShort);
    if (liveWriteDue(now: _now(), lastWriteAt: _lastWriteAt, gap: gap)) {
      _flushAlarm.cancel();
      unawaited(_flush());
      return;
    }
    final due = _lastWriteAt!.add(gap);
    _flushAlarm.schedule(
      due.difference(_now()),
      () => unawaited(_flush()),
    );
  }

  Future<void> _flush() async {
    final fix = _pendingFix;
    final until = _pendingUntil;
    final started = _startedAt;
    if (fix == null || until == null || state.liveUntil == null) return;
    if (started != null &&
        !_now().isBefore(started.add(liveHardCap(debugShort: _sessionShort)))) {
      await _expire(LiveStopKind.cap);
      return;
    }
    final deadline = state.liveUntil;
    if (deadline != null &&
        liveShareExpired(now: _now(), liveUntil: deadline)) {
      await _expire(LiveStopKind.still);
      return;
    }
    await _write(fix, until);
  }

  Future<void> _write(DeviceFix fix, DateTime until) async {
    final baseId = state.baseId;
    final uid = _uid;
    if (baseId == null || uid == null) return;
    final result = await _publish(
      PublishLocationParams(
        baseId: baseId,
        uid: uid,
        fix: fix,
        liveUntil: until,
      ),
    );
    if (!mounted || state.baseId != baseId) return;
    if (result.isLeft) {
      _fail(_failure(result));
      return;
    }
    _lastWriteAt = _now();
    _writtenUntil = until;
    if (identical(_pendingFix, fix)) {
      _pendingFix = null;
      _pendingUntil = null;
      _flushAlarm.cancel();
    }
  }

  Failure _failure<T>(Either<Failure, T> result) => result.fold(
      (failure) => failure, (_) => throw StateError('expected Left'));

  void _haltLocal() {
    _fixes?.cancel();
    _fixes = null;
    _alarm.cancel();
    _flushAlarm.cancel();
    unawaited(_service.stop());
    _lastWriteAt = null;
    _startedAt = null;
    _writtenUntil = null;
    _anchor = null;
    _pendingFix = null;
    _pendingUntil = null;
    _answered.clear();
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
    _flushAlarm.cancel();
    super.dispose();
  }
}
