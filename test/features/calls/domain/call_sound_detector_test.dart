import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/call_sound_choices.dart';
import 'package:moonbase_skeleton/features/calls/domain/call_sound_detector.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_sound.dart';

const CallParticipant _local = CallParticipant(
  userId: UserId('ada'),
  displayName: 'Ada',
  isLocal: true,
  isSpeaking: false,
  isMuted: false,
);

const CallParticipant _bob = CallParticipant(
  userId: UserId('bob'),
  displayName: 'Bob',
  isLocal: false,
  isSpeaking: false,
  isMuted: false,
);

const CallParticipant _cara = CallParticipant(
  userId: UserId('cara'),
  displayName: 'Cara',
  isLocal: false,
  isSpeaking: false,
  isMuted: false,
);

void main() {
  group('resolveCallSound', () {
    test('a null scope and a real scope both use the built-in chime', () {
      expect(
        resolveCallSound(scope: null, role: CallSoundRole.join),
        BuiltInChime.join,
      );
      expect(
        resolveCallSound(
          scope: CallScope.base(const BaseId('base-1')),
          role: CallSoundRole.leave,
        ),
        BuiltInChime.leave,
      );
    });
  });

  group('CallSoundDetector', () {
    late CallSoundDetector detector;

    setUp(() => detector = CallSoundDetector());

    void connectWith(List<CallParticipant> people) {
      expect(
        detector.onParticipants(CallSessionState.connecting, people),
        isEmpty,
      );
      expect(
        detector.onSnapshot(CallSessionState.connected, people),
        isEmpty,
      );
    }

    test(
        'the first connected roster is silent, including a roster published first',
        () {
      connectWith(const <CallParticipant>[_local, _bob]);
    });

    test('several remote joins in one update are one join cue', () {
      connectWith(const <CallParticipant>[_local]);

      expect(
        detector.onParticipants(
          CallSessionState.connected,
          const <CallParticipant>[_local, _bob, _cara],
        ),
        <CallSoundRole>[CallSoundRole.join],
      );
    });

    test('a remote leave is one leave cue', () {
      connectWith(const <CallParticipant>[_local, _bob]);

      expect(
        detector.onParticipants(
          CallSessionState.connected,
          const <CallParticipant>[_local],
        ),
        <CallSoundRole>[CallSoundRole.leave],
      );
    });

    test('a mixed change is one join cue and one leave cue', () {
      connectWith(const <CallParticipant>[_local, _bob]);

      expect(
        detector.onParticipants(
          CallSessionState.connected,
          const <CallParticipant>[_local, _cara],
        ),
        <CallSoundRole>[CallSoundRole.join, CallSoundRole.leave],
      );
    });

    test('the local participant, mute, and speaking are not identities', () {
      connectWith(const <CallParticipant>[_local, _bob]);

      const CallParticipant loudBob = CallParticipant(
        userId: UserId('bob'),
        displayName: 'Bob',
        isLocal: false,
        isSpeaking: true,
        isMuted: true,
      );
      const CallParticipant secondLocal = CallParticipant(
        userId: UserId('bea'),
        displayName: 'Bea',
        isLocal: true,
        isSpeaking: false,
        isMuted: false,
      );

      expect(
        detector.onParticipants(
          CallSessionState.connected,
          const <CallParticipant>[_local, loudBob, secondLocal],
        ),
        isEmpty,
      );
    });

    test('an ended call baselines the next call instead of chiming it', () {
      connectWith(const <CallParticipant>[_local, _bob]);
      expect(
        detector.onSnapshot(
          CallSessionState.ended,
          const <CallParticipant>[_local, _bob],
        ),
        isEmpty,
      );

      connectWith(const <CallParticipant>[_local, _bob, _cara]);
    });

    test(
        'reconnecting suppresses cues and the next roster is a silent baseline',
        () {
      connectWith(const <CallParticipant>[_local, _bob]);

      expect(
        detector.onSnapshot(
          CallSessionState.reconnecting,
          const <CallParticipant>[_local, _bob],
        ),
        isEmpty,
      );
      expect(
        detector.onParticipants(
          CallSessionState.reconnecting,
          const <CallParticipant>[_local],
        ),
        isEmpty,
      );
      expect(
        detector.onSnapshot(
          CallSessionState.connected,
          const <CallParticipant>[_local],
        ),
        isEmpty,
      );
      expect(
        detector.onParticipants(
          CallSessionState.connected,
          const <CallParticipant>[_local, _cara],
        ),
        isEmpty,
      );

      expect(
        detector.onParticipants(
          CallSessionState.connected,
          const <CallParticipant>[_local, _cara, _bob],
        ),
        <CallSoundRole>[CallSoundRole.join],
      );
    });
  });
}
