/// A call answered over the lock screen. Owned by the ring plugin; Dart only
/// mirrors this value from [readLockedCall] and `lockedCallChanged`.
class LockedCall {
  const LockedCall({required this.baseId, required this.callId});

  final String baseId;
  final String callId;

  @override
  bool operator ==(Object other) {
    return other is LockedCall &&
        other.baseId == baseId &&
        other.callId == callId;
  }

  @override
  int get hashCode => Object.hash(baseId, callId);
}
