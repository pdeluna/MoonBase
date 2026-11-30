import 'package:flutter/services.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_sound.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_sound_player.dart';

const String callSoundsChannelName = 'moonbase/call_sounds';

/// Android chime player. The platform generates the tone.
class MethodChannelCallSoundPlayer implements CallSoundPlayer {
  const MethodChannelCallSoundPlayer({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(callSoundsChannelName);

  final MethodChannel _channel;

  @override
  Future<void> play(CallSoundSource source) {
    final String id = switch (source) {
      BuiltInChime(:final id) => id,
    };
    return _channel.invokeMethod<void>('play', <String, String>{'id': id});
  }
}

/// Android plays the chime. Every other platform is silent.
CallSoundPlayer callSoundPlayerFor(TargetPlatform platform) {
  if (platform == TargetPlatform.android) {
    return const MethodChannelCallSoundPlayer();
  }
  return const NoopCallSoundPlayer();
}
