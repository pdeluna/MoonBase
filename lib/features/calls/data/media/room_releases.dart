import 'dart:async';

import 'package:flutter/foundation.dart';

/// How long a new call waits for the previous room to finish releasing.
///
/// A release normally takes well under a second. With the camera on it can
/// take longer: LiveKit waits up to 10 s for the engine to close, and on
/// Android stopping a camera waits for the camera to report closed, with no
/// timeout of its own. Past this bound the next call starts anyway and the
/// old release carries on in the background.
const Duration kRoomReleaseTimeout = Duration(seconds: 8);

/// Room releases that are still running, so the next connect can wait for
/// them instead of building a new room while the old one tears down.
///
/// Each release is bounded by [timeout] and never throws to its callers.
/// A release that runs past [timeout] is not cancelled (Dart can't cancel a
/// future); it is logged and no longer waited on.
class RoomReleases {
  RoomReleases({this.timeout = kRoomReleaseTimeout});

  final Duration timeout;
  Future<void> _settled = Future<void>.value();

  /// Completes when every release started so far has finished or timed out.
  Future<void> get settled => _settled;

  /// Starts [release] immediately. Completes when it finishes or [timeout]
  /// passes, whichever is first. Never completes with an error.
  Future<void> run(Future<void> Function() release) {
    final bounded = _bounded(release);
    final previous = _settled;
    _settled = Future.wait<void>([previous, bounded]).then<void>((_) {});
    return bounded;
  }

  Future<void> _bounded(Future<void> Function() release) async {
    try {
      await Future<void>.sync(release).timeout(timeout);
    } on TimeoutException {
      debugPrint(
        'Call room release still running after $timeout; '
        'the next call starts without waiting for it.',
      );
    } catch (error, stack) {
      debugPrint('Call room release failed: $error\n$stack');
    }
  }
}
