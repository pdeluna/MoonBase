import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';

/// One ring sheet: a base and the media session's call.
@immutable
class RingScope {
  const RingScope({required this.baseId, required this.callId});

  final BaseId baseId;
  final CallId callId;

  @override
  bool operator ==(Object other) {
    return other is RingScope &&
        other.baseId == baseId &&
        other.callId == callId;
  }

  @override
  int get hashCode => Object.hash(baseId, callId);

  @override
  String toString() => 'RingScope(${baseId.value}, ${callId.value})';
}
