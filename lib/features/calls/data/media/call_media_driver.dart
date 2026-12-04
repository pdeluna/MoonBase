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

  Future<void> setCameraEnabled(bool enabled);

  Future<void> switchCamera();
}

class CallMediaDriverParticipant {
  const CallMediaDriverParticipant({
    required this.identity,
    required this.name,
    required this.isLocal,
    required this.isSpeaking,
    required this.isMuted,
    this.isCameraOn = false,
    this.isScreenSharing = false,
  });

  final String identity;
  final String name;
  final bool isLocal;
  final bool isSpeaking;

  /// True when there is no microphone publication.
  final bool isMuted;

  /// Camera published and not muted.
  final bool isCameraOn;

  /// Screen share published and not muted.
  final bool isScreenSharing;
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

/// The SDK refused the camera because the OS denied access.
class CameraAccessDeniedException implements Exception {
  CameraAccessDeniedException(this.cause);

  final Object cause;

  @override
  String toString() => 'Camera access denied ($cause)';
}
