import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:livekit_client/livekit_client.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/media/call_media_driver.dart';
import 'package:moonbase_skeleton/features/calls/data/media/livekit_room_call_media_driver.dart';
import 'package:moonbase_skeleton/features/calls/presentation/video/call_video_views.dart';

/// Finds the live video track for one participant and source, or null.
typedef CallVideoTrackLookup = VideoTrack? Function(
  String identity, {
  required bool isLocal,
  required CallVideoSource source,
});

/// [CallVideoViews] over LiveKit. The only data-layer file that imports
/// presentation (see [CallVideoViews]): a widget-returning port cannot live
/// in domain, so this narrow exception is deliberate.
class LiveKitCallVideoViews implements CallVideoViews {
  LiveKitCallVideoViews({
    required Stream<CallMediaDriverEvent> changes,
    required CallVideoTrackLookup lookup,
  })  : _changes = changes,
        _lookup = lookup;

  /// Production wiring: the driver's events and its current room.
  factory LiveKitCallVideoViews.fromDriver(LiveKitRoomCallMediaDriver driver) =>
      LiveKitCallVideoViews(
        changes: driver.events,
        lookup: (
          String identity, {
          required bool isLocal,
          required CallVideoSource source,
        }) =>
            _trackIn(driver.room, identity, isLocal: isLocal, source: source),
      );

  final Stream<CallMediaDriverEvent> _changes;
  final CallVideoTrackLookup _lookup;

  @override
  Widget participantVideo(
    UserId id, {
    required CallVideoSource source,
    required bool isLocal,
    required Widget placeholder,
    CallVideoFit fit = CallVideoFit.cover,
  }) =>
      _LiveParticipantVideo(
        key: ValueKey('${id.value}-${source.name}'),
        changes: _changes,
        resolve: () => _lookup(id.value, isLocal: isLocal, source: source),
        placeholder: placeholder,
        fit: fit,
      );

  static VideoTrack? _trackIn(
    Room? room,
    String identity, {
    required bool isLocal,
    required CallVideoSource source,
  }) {
    if (room == null) return null;
    final Participant? participant =
        isLocal ? room.localParticipant : room.remoteParticipants[identity];
    if (participant == null || participant.identity != identity) return null;
    final publication = participant.getTrackPublicationBySource(
      source == CallVideoSource.camera
          ? TrackSource.camera
          : TrackSource.screenShareVideo,
    );
    if (publication == null || publication.muted) return null;
    final track = publication.track;
    return track is VideoTrack ? track : null;
  }
}

class _LiveParticipantVideo extends StatefulWidget {
  const _LiveParticipantVideo({
    super.key,
    required this.changes,
    required this.resolve,
    required this.placeholder,
    required this.fit,
  });

  final Stream<CallMediaDriverEvent> changes;
  final VideoTrack? Function() resolve;
  final Widget placeholder;
  final CallVideoFit fit;

  @override
  State<_LiveParticipantVideo> createState() => _LiveParticipantVideoState();
}

class _LiveParticipantVideoState extends State<_LiveParticipantVideo> {
  late final StreamSubscription<CallMediaDriverEvent> _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = widget.changes.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.resolve();
    if (track == null) return widget.placeholder;
    // Mirror mode `auto` mirrors only the local front camera, never a screen
    // (confirmed in STOP 0). Cover fills the tile; contain letterboxes.
    return VideoTrackRenderer(
      track,
      key: ValueKey(track.sid),
      fit: widget.fit == CallVideoFit.contain
          ? VideoViewFit.contain
          : VideoViewFit.cover,
    );
  }
}
