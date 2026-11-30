import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/features/calls/domain/call_sound_choices.dart';
import 'package:moonbase_skeleton/features/calls/domain/call_sound_detector.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_sound.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_sound_player.dart';

/// Plays a join or leave chime from the media session.
///
/// The snapshot stream is synchronous, so this only enqueues. Playback
/// waits out that delivery before it touches the player, and it never
/// calls back into the session. The sounds switch is read at play time.
/// A player error is logged and the queue continues.
///
/// The session retains this listener for the process lifetime.
class CallSoundCues {
  CallSoundCues({
    required CallMediaSession session,
    required CallSoundChoices choices,
    required CallSoundPlayer player,
    required bool Function() soundsEnabled,
  })  : _session = session,
        _choices = choices,
        _player = player,
        _soundsEnabled = soundsEnabled {
    session.snapshots.listen(_onSnapshot);
    session.participants.listen(_onParticipants);
  }

  final CallMediaSession _session;
  final CallSoundChoices _choices;
  final CallSoundPlayer _player;
  final bool Function() _soundsEnabled;
  final CallSoundDetector _detector = CallSoundDetector();

  Future<void> _tail = Future<void>.value();

  void _onSnapshot(CallSessionSnapshot snapshot) {
    _enqueue(
      _detector.onSnapshot(snapshot.state, _session.currentParticipants),
    );
  }

  void _onParticipants(List<CallParticipant> participants) {
    _enqueue(
      _detector.onParticipants(_session.current.state, participants),
    );
  }

  void _enqueue(List<CallSoundRole> cues) {
    if (cues.isEmpty) return;
    _tail = _tail.then((_) => _play(cues));
  }

  Future<void> _play(List<CallSoundRole> cues) async {
    await Future<void>.value();
    if (!_soundsEnabled()) return;
    for (final CallSoundRole role in cues) {
      try {
        await _player.play(
          resolveCallSound(scope: null, role: role, choices: _choices),
        );
      } catch (error, stackTrace) {
        debugPrint('Call sound failed: $error\n$stackTrace');
      }
    }
  }
}
