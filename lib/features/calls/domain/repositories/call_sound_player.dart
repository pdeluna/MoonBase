import 'package:moonbase_skeleton/features/calls/domain/entities/call_sound.dart';

/// Plays one chime. A failure is the caller's to log.
abstract class CallSoundPlayer {
  const CallSoundPlayer();

  Future<void> play(CallSoundSource source);
}

/// iOS and every non-Android target. Does not touch the platform.
class NoopCallSoundPlayer implements CallSoundPlayer {
  const NoopCallSoundPlayer();

  @override
  Future<void> play(CallSoundSource source) async {}
}
