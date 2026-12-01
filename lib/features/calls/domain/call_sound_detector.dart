import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_sound.dart';

/// Remote identity changes that should make a chime.
///
/// The first connected roster is the baseline and is silent. After that,
/// remote identities are compared as a set: several joins in one update
/// are one join, a mixed change is one join and one leave, and mute or
/// speaking is not an identity. The local participant is ignored.
///
/// Reconnecting suppresses cues. The next roster after the following
/// connected snapshot is a silent re-baseline. That roster is published
/// after the connected snapshot, because the driver emits reconnected
/// and then the fresh participant list.
class CallSoundDetector {
  Set<String>? _remoteIds;
  var _rebaseline = false;

  List<CallSoundRole> onSnapshot(
    CallSessionState state,
    List<CallParticipant> participants,
  ) {
    if (state == CallSessionState.reconnecting) {
      _rebaseline = true;
      return const <CallSoundRole>[];
    }
    if (state == CallSessionState.idle || state == CallSessionState.ended) {
      _remoteIds = null;
      _rebaseline = false;
      return const <CallSoundRole>[];
    }
    if (state == CallSessionState.connected && _remoteIds == null) {
      _remoteIds = _ids(participants);
      _rebaseline = false;
    }
    return const <CallSoundRole>[];
  }

  List<CallSoundRole> onParticipants(
    CallSessionState state,
    List<CallParticipant> participants,
  ) {
    if (state == CallSessionState.reconnecting) {
      return const <CallSoundRole>[];
    }
    if (state != CallSessionState.connected) {
      return const <CallSoundRole>[];
    }
    final Set<String> next = _ids(participants);
    if (_rebaseline || _remoteIds == null) {
      _remoteIds = next;
      _rebaseline = false;
      return const <CallSoundRole>[];
    }
    final Set<String> previous = _remoteIds!;
    final bool joined = next.difference(previous).isNotEmpty;
    final bool left = previous.difference(next).isNotEmpty;
    _remoteIds = next;
    return <CallSoundRole>[
      if (joined) CallSoundRole.join,
      if (left) CallSoundRole.leave,
    ];
  }

  static Set<String> _ids(List<CallParticipant> participants) {
    return <String>{
      for (final CallParticipant person in participants)
        if (!person.isLocal) person.userId.value,
    };
  }
}
