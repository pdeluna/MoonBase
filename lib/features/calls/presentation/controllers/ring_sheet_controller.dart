import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base_member.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_sheet_rows.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/cancel_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/ring_everyone.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/ring_member.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/watch_rings.dart';

/// Members of one base. The sheet loads them once; there is no members provider.
typedef ListRingSheetMembers = Future<Either<Failure, List<BaseMember>>>
    Function(BaseId baseId);

const _unchanged = Object();

class RingSheetState {
  const RingSheetState({
    required this.now,
    this.members = const AsyncValue<List<BaseMember>>.loading(),
    this.rings = const AsyncValue<List<MemberRing>>.loading(),
    this.unreachable = const <UserId>{},
    this.busy = false,
    this.failure,
  });

  /// The clock the rows compare with `expiresAt`. The controller moves it
  /// forward at the next ringing expiry or label window.
  final DateTime now;
  final AsyncValue<List<BaseMember>> members;
  final AsyncValue<List<MemberRing>> rings;

  /// People whose last `ringing` result named zero devices.
  final Set<UserId> unreachable;

  /// True while a ring or cancel request is in flight.
  final bool busy;

  /// Sheet-level failure. A swallowed [NotARingTargetFailure] is never stored.
  /// Cleared when the next action starts, and five seconds after it is set.
  final Failure? failure;

  RingSheetState copyWith({
    DateTime? now,
    AsyncValue<List<BaseMember>>? members,
    AsyncValue<List<MemberRing>>? rings,
    Set<UserId>? unreachable,
    bool? busy,
    Object? failure = _unchanged,
  }) {
    return RingSheetState(
      now: now ?? this.now,
      members: members ?? this.members,
      rings: rings ?? this.rings,
      unreachable: unreachable ?? this.unreachable,
      busy: busy ?? this.busy,
      failure:
          identical(failure, _unchanged) ? this.failure : failure as Failure?,
    );
  }
}

/// Live rings and the three ring actions for one call.
///
/// Nothing writes the ring doc when it expires, so this schedules a rebuild
/// at the earliest future boundary, then schedules the next one. A boundary
/// is a ringing doc's `expiresAt`, or `expiresAt` plus [ringSheetRecent] for
/// a ringing or cancelled doc. [dispose] cancels that timer.
///
/// [NotARingTargetFailure] is ignored: that person joined before the request
/// landed, and the participant list drops their row. Any other failure is
/// kept for the sheet, including [RingAllCooldownFailure]. The next action
/// clears it, and it clears itself five seconds after it was set.
/// [RingSheetState.busy] is true while a request is in flight.
class RingSheetController extends StateNotifier<RingSheetState> {
  RingSheetController({
    required RingScope scope,
    required WatchRings watchRings,
    required RingMember ringMember,
    required RingEveryone ringEveryone,
    required CancelRing cancelRing,
    required ListRingSheetMembers listMembers,
    DateTime Function()? clock,
  })  : _scope = scope,
        _watchRings = watchRings,
        _ringMember = ringMember,
        _ringEveryone = ringEveryone,
        _cancelRing = cancelRing,
        _listMembers = listMembers,
        _clock = clock ?? DateTime.now,
        super(RingSheetState(now: (clock ?? DateTime.now)())) {
    _ringsSub = _watchRings(_scope).listen(_onRings, onError: _onRingsError);
    unawaited(_loadMembers());
  }

  final RingScope _scope;
  final WatchRings _watchRings;
  final RingMember _ringMember;
  final RingEveryone _ringEveryone;
  final CancelRing _cancelRing;
  final ListRingSheetMembers _listMembers;
  final DateTime Function() _clock;

  StreamSubscription<List<MemberRing>>? _ringsSub;
  Timer? _expiry;
  Timer? _failureClear;
  var _busy = false;

  @override
  void dispose() {
    _expiry?.cancel();
    _failureClear?.cancel();
    _ringsSub?.cancel();
    super.dispose();
  }

  Future<void> ringMember(UserId userId) {
    return _run(
      () => _ringMember(RingMemberParams(scope: _scope, userId: userId)),
    );
  }

  Future<void> ringEveryone() => _run(() => _ringEveryone(_scope));

  Future<void> cancel(UserId userId) {
    return _run(
      () => _cancelRing(CancelRingParams(scope: _scope, userId: userId)),
    );
  }

  Future<void> _loadMembers() async {
    final result = await _listMembers(_scope.baseId);
    if (!mounted) return;
    switch (result) {
      case Left(:final value):
        state = state.copyWith(
          members: AsyncValue<List<BaseMember>>.error(value, StackTrace.empty),
        );
      case Right(:final value):
        state = state.copyWith(
          members: AsyncValue.data(List<BaseMember>.unmodifiable(value)),
        );
    }
  }

  void _onRings(List<MemberRing> rings) {
    if (!mounted) return;
    state = state.copyWith(
      rings: AsyncValue.data(List<MemberRing>.unmodifiable(rings)),
      now: _clock(),
    );
    _armExpiry();
  }

  void _onRingsError(Object error, StackTrace stackTrace) {
    if (!mounted) return;
    final failure = error is Failure ? error : mapException(error);
    state = state.copyWith(
      rings: AsyncValue<List<MemberRing>>.error(failure, stackTrace),
      now: _clock(),
    );
    _armExpiry();
  }

  /// Wakes the sheet at the soonest boundary still ahead.
  ///
  /// A doc for someone already in the call can wake it early. The following
  /// arm uses whatever is still in the future, so a visible row still flips
  /// when its own boundary arrives.
  void _armExpiry() {
    _expiry?.cancel();
    _expiry = null;
    final rings = state.rings.asData?.value;
    if (rings == null) return;
    final now = state.now;
    DateTime? earliest;
    for (final ring in rings) {
      final boundaries = <DateTime>[
        if (ring.status == RingStatus.ringing) ring.expiresAt,
        if (ring.status == RingStatus.ringing ||
            ring.status == RingStatus.cancelled)
          ring.expiresAt.add(ringSheetRecent),
      ];
      for (final boundary in boundaries) {
        if (!boundary.isAfter(now)) continue;
        if (earliest == null || boundary.isBefore(earliest)) {
          earliest = boundary;
        }
      }
    }
    if (earliest == null) return;
    final due = earliest;
    _expiry = Timer(due.difference(now), () {
      if (!mounted) return;
      final clock = _clock();
      state = state.copyWith(now: clock.isBefore(due) ? due : clock);
      _armExpiry();
    });
  }

  Future<void> _run(
    Future<Either<Failure, List<RingTargetResult>>> Function() action,
  ) async {
    if (_busy) return;
    _busy = true;
    _failureClear?.cancel();
    _failureClear = null;
    state = state.copyWith(busy: true, failure: null);
    final result = await action();
    if (!mounted) return;
    _busy = false;
    switch (result) {
      case Left(:final value):
        if (value is NotARingTargetFailure) {
          state = state.copyWith(busy: false);
          return;
        }
        _showFailure(value);
      case Right(:final value):
        state = state.copyWith(
          busy: false,
          failure: null,
          unreachable: _unreachableAfter(value),
        );
    }
  }

  void _showFailure(Failure failure) {
    _failureClear?.cancel();
    state = state.copyWith(busy: false, failure: failure);
    _failureClear = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      state = state.copyWith(failure: null);
    });
  }

  Set<UserId> _unreachableAfter(List<RingTargetResult> results) {
    final next = <UserId>{...state.unreachable};
    for (final result in results) {
      if (result.outcome != RingOutcome.ringing) continue;
      if (result.devices == 0) {
        next.add(result.userId);
      } else {
        next.remove(result.userId);
      }
    }
    return Set<UserId>.unmodifiable(next);
  }
}
