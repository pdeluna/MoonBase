import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';

/// What `ringCall` did for one person. This is a result, not a [Failure].
enum RingOutcome { ringing, alreadyRinging, limitReached, cancelled }

@immutable
class RingTargetResult {
  const RingTargetResult({
    required this.userId,
    required this.outcome,
    required this.devices,
  });

  final UserId userId;
  final RingOutcome outcome;

  /// Android devices the ring was sent to. Zero with [RingOutcome.ringing]
  /// means the doc was written and no phone could be reached.
  final int devices;

  @override
  bool operator ==(Object other) {
    return other is RingTargetResult &&
        other.userId == userId &&
        other.outcome == outcome &&
        other.devices == devices;
  }

  @override
  int get hashCode => Object.hash(userId, outcome, devices);

  @override
  String toString() =>
      'RingTargetResult(${userId.value}, ${outcome.name}, $devices)';
}
