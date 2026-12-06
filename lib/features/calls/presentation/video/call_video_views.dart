import 'package:flutter/widgets.dart';

import 'package:moonbase_skeleton/core/ids.dart';

/// Which video a tile shows.
enum CallVideoSource { camera, screen }

/// How the live video fills its tile.
enum CallVideoFit { cover, contain }

/// Builds the live video for one participant and source.
///
/// A UI port: presentation depends on this interface; the LiveKit
/// implementation lives in `data/media/livekit_call_video_views.dart`. That
/// file is the only data-layer file allowed to import presentation, because
/// a widget-returning port can't live in domain. Keep this file free of
/// LiveKit and Firebase — it imports only Flutter and `core/ids.dart`.
abstract class CallVideoViews {
  /// The participant's live video, or [placeholder] while there is none
  /// (camera off, not yet subscribed, or the participant isn't in the room).
  /// Rebuilds itself when the room's tracks change.
  Widget participantVideo(
    UserId id, {
    required CallVideoSource source,
    required bool isLocal,
    required Widget placeholder,
    CallVideoFit fit = CallVideoFit.cover,
  });
}

/// For tests and idle states: always the placeholder.
class PlaceholderCallVideoViews implements CallVideoViews {
  const PlaceholderCallVideoViews();

  @override
  Widget participantVideo(
    UserId id, {
    required CallVideoSource source,
    required bool isLocal,
    required Widget placeholder,
    CallVideoFit fit = CallVideoFit.cover,
  }) =>
      placeholder;
}
