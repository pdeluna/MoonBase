import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/call_sound_cues.dart';
import 'package:moonbase_skeleton/features/calls/domain/call_sound_choices.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_sound.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_sound_player.dart';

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

void main() {
  late _Session session;
  late _Player player;

  setUp(() {
    session = _Session();
    player = _Player();
  });

  tearDown(() => session.close());

  CallSoundCues listen() {
    return CallSoundCues(
      session: session,
      choices: const NoBaseCallSoundChoices(),
      player: player,
      soundsEnabled: () => true,
    );
  }

  Future<void> joinBob() async {
    session.people = const <CallParticipant>[_local];
    session.emit(CallSessionState.connected);
    session.people = const <CallParticipant>[_local, _bob];
    session.emitPeople();
    await pumpEventQueue();
  }

  test('a remote join plays the join chime', () async {
    listen();

    await joinBob();

    expect(player.played, <CallSoundSource>[BuiltInChime.join]);
  });

  test('the switch is read at play time and off plays nothing', () async {
    var enabled = true;
    CallSoundCues(
      session: session,
      choices: const NoBaseCallSoundChoices(),
      player: player,
      soundsEnabled: () => enabled,
    );

    session.people = const <CallParticipant>[_local];
    session.emit(CallSessionState.connected);
    enabled = false;
    session.people = const <CallParticipant>[_local, _bob];
    session.emitPeople();
    await pumpEventQueue();

    expect(player.played, isEmpty);
  });

  test('a player error is ignored and the next chime still plays', () async {
    listen();
    player.failNext = StateError('audio');

    await joinBob();
    session.people = const <CallParticipant>[_local];
    session.emitPeople();
    await pumpEventQueue();

    expect(player.played, <CallSoundSource>[
      BuiltInChime.join,
      BuiltInChime.leave,
    ]);
  });
}

class _Player implements CallSoundPlayer {
  final List<CallSoundSource> played = <CallSoundSource>[];
  Object? failNext;

  @override
  Future<void> play(CallSoundSource source) async {
    played.add(source);
    final Object? error = failNext;
    failNext = null;
    if (error != null) throw error;
  }
}

class _Session implements CallMediaSession {
  final StreamController<CallSessionSnapshot> _snapshots =
      StreamController<CallSessionSnapshot>.broadcast(sync: true);
  final StreamController<List<CallParticipant>> _peopleEvents =
      StreamController<List<CallParticipant>>.broadcast(sync: true);

  CallSessionSnapshot _current =
      const CallSessionSnapshot(state: CallSessionState.idle);
  List<CallParticipant> people = const <CallParticipant>[];

  void emit(CallSessionState state) {
    final bool busy = state == CallSessionState.connecting ||
        state == CallSessionState.connected ||
        state == CallSessionState.reconnecting;
    _current = CallSessionSnapshot(
      state: state,
      callId: busy ? const CallId('call-1') : null,
    );
    _snapshots.add(_current);
  }

  void emitPeople() {
    _peopleEvents.add(people);
  }

  Future<void> close() async {
    await _snapshots.close();
    await _peopleEvents.close();
  }

  @override
  CallSessionSnapshot get current => _current;

  @override
  Stream<CallSessionSnapshot> get snapshots => _snapshots.stream;

  @override
  List<CallParticipant> get currentParticipants => people;

  @override
  Stream<List<CallParticipant>> get participants => _peopleEvents.stream;

  @override
  Future<void> connect(CallTicket ticket) =>
      throw StateError('cues must not call the session');

  @override
  Future<void> leave() => throw StateError('cues must not call the session');

  @override
  Future<void> setMicEnabled(bool enabled) =>
      throw StateError('cues must not call the session');

  @override
  Future<void> setSpeakerOn(bool on) =>
      throw StateError('cues must not call the session');

  @override
  Future<void> setCameraEnabled(bool enabled) =>
      throw StateError('cues must not call the session');

  @override
  Future<void> switchCamera() =>
      throw StateError('cues must not call the session');
}
