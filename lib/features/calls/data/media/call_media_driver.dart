/// What the media session needs from a call SDK, without the SDK's types.
///
/// [events] is one broadcast stream for the driver's whole life. [connect]
/// opens a new room. [disconnect] releases it and is safe to call before,
/// during, or after [connect], including twice.
abstract class CallMediaDriver {
  Stream<CallMediaDriverEvent> get events;

  List<CallMediaDriverParticipant> get participants;

  Future<void> connect({required String url, required String token});

  Future<void> disconnect();

  Future<void> setMicEnabled(bool enabled);

  Future<void> setSpeakerOn(bool on);
}

class CallMediaDriverParticipant {
  const CallMediaDriverParticipant({
    required this.identity,
    required this.name,
    required this.isLocal,
    required this.isSpeaking,
    required this.isMuted,
  });

  final String identity;
  final String name;
  final bool isLocal;
  final bool isSpeaking;

  /// True when there is no microphone publication.
  final bool isMuted;
}

/// The room is trying to restore the connection.
final class CallMediaReconnecting extends CallMediaDriverEvent {
  const CallMediaReconnecting();
}

/// The room finished restoring the connection.
final class CallMediaReconnected extends CallMediaDriverEvent {
  const CallMediaReconnected();
}

/// The room is gone, whatever the SDK's reason was.
final class CallMediaDisconnected extends CallMediaDriverEvent {
  const CallMediaDisconnected();
}

/// [CallMediaDriver.participants] has a new value.
final class CallMediaParticipantsChanged extends CallMediaDriverEvent {
  const CallMediaParticipantsChanged();
}

sealed class CallMediaDriverEvent {
  const CallMediaDriverEvent();
}

/// The SDK refused the microphone because the OS denied access.
class MicrophoneAccessDeniedException implements Exception {
  MicrophoneAccessDeniedException(this.cause);

  final Object cause;

  @override
  String toString() => 'Microphone access denied ($cause)';
}
