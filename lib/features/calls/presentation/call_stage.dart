import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';

/// Who fills the stage, strip, grid, and audio-only row for one call frame.
class CallStageLayout {
  const CallStageLayout({
    required this.staged,
    required this.stripVideo,
    required this.video,
    required this.audioOnly,
  });

  /// Null means the voice (tile-grid) layout: nobody has a camera on.
  final CallParticipant? staged;

  /// Camera-on participants excluding [staged], in participant order.
  final List<CallParticipant> stripVideo;

  /// All camera-on participants, in participant order (grid view).
  final List<CallParticipant> video;

  /// Camera-off participants, in participant order.
  final List<CallParticipant> audioOnly;
}

/// Picks the stage participant and partitions the rest for strip / grid.
///
/// Staged is [selected] when that person is present with camera on;
/// otherwise the first remote with camera on; otherwise the local
/// participant if their camera is on; otherwise null.
CallStageLayout resolveCallStage(
  List<CallParticipant> participants,
  UserId? selected,
) {
  final video =
      participants.where((participant) => participant.isCameraOn).toList();
  final audioOnly =
      participants.where((participant) => !participant.isCameraOn).toList();

  CallParticipant? staged;
  if (video.isNotEmpty) {
    if (selected != null) {
      for (final participant in video) {
        if (participant.userId == selected) {
          staged = participant;
          break;
        }
      }
    }
    if (staged == null) {
      for (final participant in video) {
        if (!participant.isLocal) {
          staged = participant;
          break;
        }
      }
    }
    if (staged == null) {
      for (final participant in video) {
        if (participant.isLocal) {
          staged = participant;
          break;
        }
      }
    }
  }

  final stripVideo = staged == null
      ? const <CallParticipant>[]
      : video
          .where((participant) => participant.userId != staged!.userId)
          .toList();

  return CallStageLayout(
    staged: staged,
    stripVideo: stripVideo,
    video: video,
    audioOnly: audioOnly,
  );
}
