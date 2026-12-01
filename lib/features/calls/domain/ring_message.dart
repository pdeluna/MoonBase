import 'package:flutter/foundation.dart';

/// Shown when a ring name arrives blank.
const String ringFallbackName = 'MoonBase';

/// An accept this long after expiry is a replay of an old launch intent.
const int pendingAcceptReplayGraceMs = 120000;

/// A blank or missing name is [ringFallbackName].
String ringDisplayName(String raw) {
  final String trimmed = raw.trim();
  return trimmed.isEmpty ? ringFallbackName : trimmed;
}

enum ShownRingPhase { ringing, accepted, declined, cancelled, dismissed }

/// Why a `ring_cancel` ended the ring. Anything else is treated as absent.
enum RingCancelReason { answered, cancelled, callEnded }

RingCancelReason? ringCancelReason(String? raw) {
  switch (raw) {
    case 'answered':
      return RingCancelReason.answered;
    case 'cancelled':
      return RingCancelReason.cancelled;
    case 'call_ended':
      return RingCancelReason.callEnded;
    default:
      return null;
  }
}

String? ringCancelReasonName(RingCancelReason? reason) {
  switch (reason) {
    case RingCancelReason.answered:
      return 'answered';
    case RingCancelReason.cancelled:
      return 'cancelled';
    case RingCancelReason.callEnded:
      return 'call_ended';
    case null:
      return null;
  }
}

/// A missed-call notice is posted only for these. `answered` and a missing
/// reason remove the ring and stay quiet.
bool missedForRingCancel(RingCancelReason? reason) {
  return reason == RingCancelReason.cancelled ||
      reason == RingCancelReason.callEnded;
}

ShownRingPhase? shownRingPhase(String raw) {
  for (final ShownRingPhase phase in ShownRingPhase.values) {
    if (phase.name == raw) return phase;
  }
  return null;
}

@immutable
class RingPayload {
  const RingPayload({
    required this.baseId,
    required this.callId,
    required this.expiresAtMs,
    required this.callerName,
    required this.baseName,
  });

  final String baseId;
  final String callId;
  final int expiresAtMs;
  final String callerName;
  final String baseName;

  String get displayCallerName => ringDisplayName(callerName);

  String get displayBaseName => ringDisplayName(baseName);

  String get title => '$displayCallerName is calling';

  String get body => displayBaseName;
}

@immutable
class RingCancelPayload {
  const RingCancelPayload({
    required this.baseId,
    required this.callId,
    required this.expiresAtMs,
    this.reason,
  });

  final String baseId;
  final String callId;
  final int expiresAtMs;
  final RingCancelReason? reason;
}

@immutable
class ShownRing {
  const ShownRing({
    required this.baseId,
    required this.callId,
    required this.expiresAtMs,
    required this.phase,
  });

  final String baseId;
  final String callId;
  final int expiresAtMs;
  final ShownRingPhase phase;
}

@immutable
class PendingRingAccept {
  const PendingRingAccept({
    required this.baseId,
    required this.callId,
    required this.expiresAtMs,
  });

  final String baseId;
  final String callId;
  final int expiresAtMs;
}

sealed class ParsedRingPush {
  const ParsedRingPush();
}

class ParsedRing extends ParsedRingPush {
  const ParsedRing(this.ring);

  final RingPayload ring;
}

class ParsedRingCancel extends ParsedRingPush {
  const ParsedRingCancel(this.cancel);

  final RingCancelPayload cancel;
}

/// A `ring` or `ring_cancel` with a base id, call id, and integer `expiresAt`.
/// Any other type, or a payload missing one of those, is null. Names may be
/// blank; the display falls back to [ringFallbackName].
ParsedRingPush? parseRingPush(Map<String, String> data) {
  final String? type = data['type'];
  if (type != 'ring' && type != 'ring_cancel') return null;
  final String baseId = data['baseId']?.trim() ?? '';
  final String callId = data['callId']?.trim() ?? '';
  final int? expiresAtMs = int.tryParse(data['expiresAt'] ?? '');
  if (baseId.isEmpty || callId.isEmpty || expiresAtMs == null) return null;
  if (type == 'ring_cancel') {
    return ParsedRingCancel(
      RingCancelPayload(
        baseId: baseId,
        callId: callId,
        expiresAtMs: expiresAtMs,
        reason: ringCancelReason(data['reason']),
      ),
    );
  }
  return ParsedRing(
    RingPayload(
      baseId: baseId,
      callId: callId,
      expiresAtMs: expiresAtMs,
      callerName: data['callerName'] ?? '',
      baseName: data['baseName'] ?? '',
    ),
  );
}

/// A ring still ahead of [now], and strictly newer than [shown] when one is stored.
bool shouldShowRing(RingPayload ring, DateTime now, ShownRing? shown) {
  if (ring.expiresAtMs <= now.millisecondsSinceEpoch) return false;
  if (shown == null) return true;
  return ring.expiresAtMs > shown.expiresAtMs;
}

bool isPendingAcceptReplay(PendingRingAccept accept, DateTime now) {
  return now.millisecondsSinceEpoch > accept.expiresAtMs + pendingAcceptReplayGraceMs;
}

/// True only while the shown ring is still ringing and all three fields match.
bool shouldCancelRing(ShownRing? shown, RingCancelPayload cancel) {
  if (shown == null || shown.phase != ShownRingPhase.ringing) return false;
  return shown.baseId == cancel.baseId &&
      shown.callId == cancel.callId &&
      shown.expiresAtMs == cancel.expiresAtMs;
}
