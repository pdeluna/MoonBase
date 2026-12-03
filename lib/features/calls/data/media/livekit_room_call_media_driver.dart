import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:moonbase_skeleton/features/calls/data/media/call_media_driver.dart';
import 'package:moonbase_skeleton/features/calls/data/media/room_releases.dart';

/// [CallMediaDriver] over a LiveKit [Room].
///
/// Each [connect] creates a new [Room] and listener, after disposing any
/// previous listener so a late event from an old room cannot end the new
/// call. [events] is one broadcast stream for this object's whole life.
/// [disconnect] drops the listener before it touches the room, and does
/// nothing when there is nothing to release. Releases are bounded and
/// tracked, and [connect] waits for any still running before it builds a
/// new room.
class LiveKitRoomCallMediaDriver implements CallMediaDriver {
  LiveKitRoomCallMediaDriver({Room Function()? createRoom})
      : _createRoom = createRoom ?? _newRoom;

  final Room Function() _createRoom;

  static Room _newRoom() => Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultCameraCaptureOptions: CameraCaptureOptions(
            params: VideoParametersPresets.h540_169,
          ),
          defaultVideoPublishOptions: VideoPublishOptions(
            simulcast: true,
          ),
        ),
      );

  // Sync so the session can see a disconnect that happens inside a driver
  // call before that call returns. Listeners must not add another event
  // from inside a listener: a sync broadcast controller throws if they do.
  final _events = StreamController<CallMediaDriverEvent>.broadcast(sync: true);

  Room? _room;
  final _releases = RoomReleases();
  EventsListener<RoomEvent>? _listener;
  var _bindGeneration = 0;
  List<CallMediaDriverParticipant> _participants = const [];
  CameraPosition _cameraPosition = CameraPosition.front;

  /// The connected room, for [LiveKitCallVideoViews] only. Null when idle.
  Room? get room => _room;

  @override
  Stream<CallMediaDriverEvent> get events => _events.stream;

  @override
  List<CallMediaDriverParticipant> get participants => _participants;

  @override
  Future<void> connect({required String url, required String token}) async {
    await disconnect();
    // A room released just before this connect (Leave, then Join right away,
    // or a remote hang-up) may still be tearing down. Wait for it, up to
    // kRoomReleaseTimeout, so its late cleanup can't stop this call's camera
    // or audio session.
    await _releases.settled;
    _cameraPosition = CameraPosition.front;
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
      await _releases.run(() => _releaseRoom(room));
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
    // Registered before the first await, so a connect that starts while this
    // release is running waits for it.
    await _releases.run(() async {
      await listener?.dispose();
      if (room != null) await _releaseRoom(room);
    });
  }

  Future<void> _releaseRoom(Room room) async {
    // Camera off first, while the room is still connected: the same call the
    // Camera switch makes mid-call. Stopping a camera on Android waits for the
    // camera to report closed, so this keeps that wait apart from the peer
    // connection teardown below.
    final local = room.localParticipant;
    if (local != null && local.isCameraEnabled()) {
      try {
        await local.setCameraEnabled(false);
      } catch (error, stack) {
        debugPrint('Call camera off before leaving failed: $error\n$stack');
      }
    }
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

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    final local = _room?.localParticipant;
    if (local == null) {
      throw StateError('Camera cannot change before the room is connected');
    }
    try {
      await local.setCameraEnabled(
        enabled,
        cameraCaptureOptions: CameraCaptureOptions(
          cameraPosition: _cameraPosition,
          params: VideoParametersPresets.h540_169,
        ),
      );
    } catch (error, stack) {
      if (isCameraAccessDenied(error)) {
        Error.throwWithStackTrace(CameraAccessDeniedException(error), stack);
      }
      rethrow;
    }
    final room = _room;
    if (room != null) _replaceParticipants(room);
  }

  @override
  Future<void> switchCamera() async {
    final local = _room?.localParticipant;
    if (local == null) {
      throw StateError('Camera cannot switch before the room is connected');
    }
    final publication = local.getTrackPublicationBySource(TrackSource.camera);
    final track = publication?.track;
    if (track is! LocalVideoTrack || publication!.muted) return; // camera off
    final next = _cameraPosition.switched();
    await track.setCameraPosition(next);
    _cameraPosition = next;
  }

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
      ..on<TrackUnpublishedEvent>((_) => ifCurrent(() => _refresh(room)))
      ..on<TrackSubscribedEvent>((_) => ifCurrent(() => _refresh(room)))
      ..on<TrackUnsubscribedEvent>((_) => ifCurrent(() => _refresh(room)));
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
    final camera = participant.getTrackPublicationBySource(TrackSource.camera);
    final screen =
        participant.getTrackPublicationBySource(TrackSource.screenShareVideo);
    return CallMediaDriverParticipant(
      identity: participant.identity,
      name: participant.name,
      isLocal: isLocal,
      isSpeaking: participant.isSpeaking,
      isMuted: isMicrophoneTrackMuted(
        published: microphone != null,
        muted: microphone?.muted ?? false,
      ),
      isCameraOn: isVideoTrackOn(
        published: camera != null,
        muted: camera?.muted ?? false,
      ),
      isScreenSharing: isVideoTrackOn(
        published: screen != null,
        muted: screen?.muted ?? false,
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

/// A video source is on when it is published and not muted. Matches
/// LiveKit's `isCameraEnabled()` and treats an unpublished track as off.
bool isVideoTrackOn({required bool published, required bool muted}) =>
    published && !muted;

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

/// Whether [error] is the camera denial `setCameraEnabled` surfaces.
///
/// LiveKit 2.14.0 has no `ensureCameraAccess`. Camera denial is the raw
/// `getUserMedia` string from flutter_webrtc on both Android and iOS
/// (`NotAllowedError`). [PlatformException] `deviceAccessDenied` is kept as
/// a defensive match; there is no camera-specific [TrackCreateException]
/// message in 2.14.0.
bool isCameraAccessDenied(Object error) {
  if (error is PlatformException && error.code == 'deviceAccessDenied') {
    return true;
  }
  if (error is String && error.contains('NotAllowedError')) {
    return true;
  }
  return false;
}
