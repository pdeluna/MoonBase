import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:moonbase_skeleton/features/calls/data/media/call_media_driver.dart';

/// [CallMediaDriver] over a LiveKit [Room].
///
/// Each [connect] creates a new [Room] and listener, after disposing any
/// previous listener so a late event from an old room cannot end the new
/// call. [events] is one broadcast stream for this object's whole life.
/// [disconnect] drops the listener before it touches the room, and does
/// nothing when there is nothing to release.
class LiveKitRoomCallMediaDriver implements CallMediaDriver {
  LiveKitRoomCallMediaDriver({Room Function()? createRoom})
      : _createRoom = createRoom ?? _newRoom;

  final Room Function() _createRoom;

  static Room _newRoom() => Room();

  // Sync so the session can see a disconnect that happens inside a driver
  // call before that call returns. Listeners must not add another event
  // from inside a listener: a sync broadcast controller throws if they do.
  final _events = StreamController<CallMediaDriverEvent>.broadcast(sync: true);

  Room? _room;
  EventsListener<RoomEvent>? _listener;
  var _bindGeneration = 0;
  List<CallMediaDriverParticipant> _participants = const [];

  @override
  Stream<CallMediaDriverEvent> get events => _events.stream;

  @override
  List<CallMediaDriverParticipant> get participants => _participants;

  @override
  Future<void> connect({required String url, required String token}) async {
    await disconnect();
    final room = _createRoom();
    final listener = room.createListener();
    final generation = ++_bindGeneration;
    _room = room;
    _listener = listener;
    _bind(listener, room, generation);
    await room.connect(url, token);
    if (!identical(_room, room)) {
      // This room was dropped while connect was in flight. connect can still
      // return, and a later disconnect() no-ops because _room is already null.
      await _releaseRoom(room);
      return;
    }
    _replaceParticipants(room);
  }

  @override
  Future<void> disconnect() async {
    final listener = _listener;
    final room = _room;
    _listener = null;
    _room = null;
    _bindGeneration++;
    _participants = const [];
    if (listener == null && room == null) return;
    if (listener != null) {
      await listener.dispose();
    }
    if (room == null) return;
    await _releaseRoom(room);
  }

  Future<void> _releaseRoom(Room room) async {
    try {
      await room.disconnect();
    } catch (error, stack) {
      debugPrint('Call room disconnect failed: $error\n$stack');
    }
    try {
      await room.dispose();
    } catch (error, stack) {
      debugPrint('Call room dispose failed: $error\n$stack');
    }
  }

  @override
  Future<void> setMicEnabled(bool enabled) async {
    final local = _room?.localParticipant;
    if (local == null) {
      throw StateError('Microphone cannot change before the room is connected');
    }
    try {
      await local.setMicrophoneEnabled(enabled);
    } catch (error, stack) {
      if (isMicrophoneAccessDenied(error)) {
        Error.throwWithStackTrace(
          MicrophoneAccessDeniedException(error),
          stack,
        );
      }
      rethrow;
    }
    final room = _room;
    if (room != null) _replaceParticipants(room);
  }

  @override
  Future<void> setSpeakerOn(bool on) =>
      AudioManager.instance.setSpeakerOutputPreferred(on);

  void _bind(EventsListener<RoomEvent> listener, Room room, int generation) {
    void ifCurrent(void Function() body) {
      if (generation != _bindGeneration || !identical(_room, room)) return;
      body();
    }

    listener
      ..on<RoomReconnectingEvent>(
        (_) => ifCurrent(() => _events.add(const CallMediaReconnecting())),
      )
      ..on<RoomResumingEvent>(
        (_) => ifCurrent(() => _events.add(const CallMediaReconnecting())),
      )
      ..on<RoomReconnectedEvent>(
        (_) => ifCurrent(() {
          // Sync broadcast: the session is connected before the roster
          // event. The fresh read has to follow reconnected, or the
          // reconnect roster is consumed while cues are still suppressed.
          _events.add(const CallMediaReconnected());
          _refresh(room);
        }),
      )
      ..on<RoomDisconnectedEvent>(
        (_) => ifCurrent(() => _events.add(const CallMediaDisconnected())),
      )
      ..on<ParticipantConnectedEvent>((_) => ifCurrent(() => _refresh(room)))
      ..on<ParticipantDisconnectedEvent>((_) => ifCurrent(() => _refresh(room)))
      ..on<TrackMutedEvent>((_) => ifCurrent(() => _refresh(room)))
      ..on<TrackUnmutedEvent>((_) => ifCurrent(() => _refresh(room)))
      ..on<ActiveSpeakersChangedEvent>((_) => ifCurrent(() => _refresh(room)))
      ..on<LocalTrackPublishedEvent>((_) => ifCurrent(() => _refresh(room)))
      ..on<LocalTrackUnpublishedEvent>((_) => ifCurrent(() => _refresh(room)))
      ..on<TrackPublishedEvent>((_) => ifCurrent(() => _refresh(room)))
      ..on<TrackUnpublishedEvent>((_) => ifCurrent(() => _refresh(room)));
  }

  void _refresh(Room room) => _replaceParticipants(room);

  void _replaceParticipants(Room room) {
    final next = _snapshot(room);
    _participants = next;
    _events.add(const CallMediaParticipantsChanged());
  }

  List<CallMediaDriverParticipant> _snapshot(Room room) {
    final list = <CallMediaDriverParticipant>[];
    final local = room.localParticipant;
    if (local != null) {
      final mapped = _participant(local, isLocal: true);
      if (mapped != null) list.add(mapped);
    }
    final remotes = room.remoteParticipants.values.toList()
      ..sort((a, b) => a.identity.compareTo(b.identity));
    for (final remote in remotes) {
      final mapped = _participant(remote, isLocal: false);
      if (mapped != null) list.add(mapped);
    }
    return List<CallMediaDriverParticipant>.unmodifiable(list);
  }

  CallMediaDriverParticipant? _participant(
    Participant participant, {
    required bool isLocal,
  }) {
    if (participant.identity.isEmpty) return null;
    final microphone =
        participant.getTrackPublicationBySource(TrackSource.microphone);
    return CallMediaDriverParticipant(
      identity: participant.identity,
      name: participant.name,
      isLocal: isLocal,
      isSpeaking: participant.isSpeaking,
      isMuted: isMicrophoneTrackMuted(
        published: microphone != null,
        muted: microphone?.muted ?? false,
      ),
    );
  }
}

/// A missing microphone publication is muted. A published one uses the
/// track's mute flag.
bool isMicrophoneTrackMuted({required bool published, required bool muted}) {
  if (!published) return true;
  return muted;
}

/// Whether [error] is the microphone denial `setMicrophoneEnabled` surfaces.
///
/// LiveKit does not wrap Android's denial. `LocalParticipant.setMicrophoneEnabled`
/// reaches `LocalTrack.createStream`, and `getUserMedia` throws the raw
/// `String` from `MediaDeviceNative` before the publish timeout starts.
/// iOS is a [TrackCreateException] after `Native.ensureMicrophoneAccess`
/// maps `PlatformException` code `deviceAccessDenied`.
bool isMicrophoneAccessDenied(Object error) {
  if (error is PlatformException && error.code == 'deviceAccessDenied') {
    return true;
  }
  if (error is TrackCreateException &&
      error.message.contains('Microphone permission')) {
    return true;
  }
  if (error is String && error.contains('NotAllowedError')) {
    return true;
  }
  return false;
}
