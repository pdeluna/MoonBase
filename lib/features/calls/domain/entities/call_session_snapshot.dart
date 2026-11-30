import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';

/// The media session's state and which call it belongs to.
///
/// [callId] is set while [state] is connecting, connected, or reconnecting.
/// It is null when [state] is idle or ended.
@immutable
class CallSessionSnapshot {
  const CallSessionSnapshot({
    required this.state,
    this.callId,
  }) : assert(
          state == CallSessionState.idle || state == CallSessionState.ended
              ? callId == null
              : callId != null,
          'callId is set only while connecting, connected, or reconnecting',
        );

  final CallSessionState state;
  final CallId? callId;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CallSessionSnapshot &&
        other.state == state &&
        other.callId == callId;
  }

  @override
  int get hashCode => Object.hash(state, callId);

  @override
  String toString() => 'CallSessionSnapshot(${state.name}, ${callId?.value})';
}
