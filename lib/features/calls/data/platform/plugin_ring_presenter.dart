import 'dart:async';

import 'package:moonbase_ring/moonbase_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';

/// [RingPresenter] over the Android `moonbase_ring` plugin.
class PluginRingPresenter implements RingPresenter {
  PluginRingPresenter({MoonbaseRing? ring}) : _ring = ring ?? MoonbaseRing() {
    _ring.setEventHandler(
      onPendingChanged: () async {
        if (!_pending.isClosed) _pending.add(null);
      },
      onLockedCallChanged: (Map<Object?, Object?>? raw) async {
        if (!_locked.isClosed) _locked.add(_parseLockedCall(raw));
      },
    );
  }

  final MoonbaseRing _ring;
  final StreamController<void> _pending = StreamController<void>.broadcast();
  final StreamController<LockedCall?> _locked =
      StreamController<LockedCall?>.broadcast();

  @override
  Future<void> show(RingPayload ring) {
    return _ring.show(
      baseId: ring.baseId,
      callId: ring.callId,
      expiresAtMs: ring.expiresAtMs,
      title: ring.title,
      body: ring.body,
      callerName: ring.displayCallerName,
    );
  }

  @override
  Future<ShownRing?> current(String baseId, String callId) async {
    final Map<Object?, Object?>? raw =
        await _ring.current(baseId: baseId, callId: callId);
    if (raw == null) return null;
    final String? shownBase = raw['baseId'] as String?;
    final String? shownCall = raw['callId'] as String?;
    final Object? expires = raw['expiresAtMs'];
    final ShownRingPhase? phase = shownRingPhase(raw['phase'] as String? ?? '');
    final int? expiresAtMs = expires is int
        ? expires
        : expires is num
            ? expires.toInt()
            : null;
    if (shownBase == null ||
        shownBase.isEmpty ||
        shownCall == null ||
        shownCall.isEmpty ||
        expiresAtMs == null ||
        phase == null) {
      return null;
    }
    return ShownRing(
      baseId: shownBase,
      callId: shownCall,
      expiresAtMs: expiresAtMs,
      phase: phase,
    );
  }

  @override
  Future<void> cancel(RingCancelPayload cancel) {
    return _ring.cancel(
      baseId: cancel.baseId,
      callId: cancel.callId,
      expiresAtMs: cancel.expiresAtMs,
      reason: ringCancelReasonName(cancel.reason),
    );
  }

  @override
  Future<void> showMissed({
    required String baseId,
    required String callId,
    required String callerName,
  }) {
    return _ring.showMissed(
      baseId: baseId,
      callId: callId,
      callerName: callerName,
    );
  }

  @override
  Future<PendingRingAccept?> readAndClearPendingAccept() async {
    final Map<Object?, Object?>? raw = await _ring.readAndClearPendingAccept();
    if (raw == null) return null;
    final String? baseId = raw['baseId'] as String?;
    final String? callId = raw['callId'] as String?;
    final Object? expires = raw['expiresAtMs'];
    final Object? accepted = raw['acceptedAtMs'];
    final int? expiresAtMs = expires is int
        ? expires
        : expires is num
            ? expires.toInt()
            : null;
    final int? acceptedAtMs = accepted is int
        ? accepted
        : accepted is num
            ? accepted.toInt()
            : null;
    if (baseId == null ||
        baseId.isEmpty ||
        callId == null ||
        callId.isEmpty ||
        expiresAtMs == null ||
        acceptedAtMs == null) {
      return null;
    }
    return PendingRingAccept(
      baseId: baseId,
      callId: callId,
      expiresAtMs: expiresAtMs,
      acceptedAtMs: acceptedAtMs,
    );
  }

  @override
  Future<String?> readAndClearPendingBaseOpen() {
    return _ring.readAndClearPendingBaseOpen();
  }

  @override
  Stream<void> get pendingChanges => _pending.stream;

  @override
  Future<void> setAppearance(RingAppearance appearance) {
    return _ring.setAppearance(
      mode: appearance.mode,
      background: appearance.background,
      primaryText: appearance.primaryText,
      secondaryText: appearance.secondaryText,
      track: appearance.track,
      thumb: appearance.thumb,
      accept: appearance.accept,
      decline: appearance.decline,
    );
  }

  @override
  Future<void> setAnswerWithoutUnlocking(bool enabled) {
    return _ring.setAnswerWithoutUnlocking(enabled);
  }

  @override
  Future<LockedCall?> readLockedCall() async {
    return _parseLockedCall(await _ring.readLockedCall());
  }

  @override
  Future<void> endLockedCall() {
    return _ring.endLockedCall();
  }

  @override
  Future<void> requestDismissKeyguard() {
    return _ring.requestDismissKeyguard();
  }

  @override
  Stream<LockedCall?> get lockedCallChanges => _locked.stream;

  LockedCall? _parseLockedCall(Map<Object?, Object?>? raw) {
    if (raw == null) return null;
    final String? baseId = raw['baseId'] as String?;
    final String? callId = raw['callId'] as String?;
    if (baseId == null || baseId.isEmpty || callId == null || callId.isEmpty) {
      return null;
    }
    return LockedCall(baseId: baseId, callId: callId);
  }
}
