import 'package:moonbase_skeleton/core/failure.dart';

/// The call the user tried to join is no longer live.
class CallEndedFailure extends Failure {
  const CallEndedFailure([super.message = 'This call has ended.']);
}

/// The OS denied microphone access.
class MicrophonePermissionFailure extends Failure {
  const MicrophonePermissionFailure([
    super.message = 'MoonBase needs microphone access to join calls.',
  ]);
}

/// The OS denied camera access when turning the camera on.
class CameraPermissionFailure extends Failure {
  const CameraPermissionFailure([
    super.message = 'MoonBase needs camera access for video.',
  ]);
}

/// The media session could not connect.
class CallConnectFailure extends Failure {
  const CallConnectFailure([
    super.message =
        "Couldn't connect to the call. Try again or switch networks.",
  ]);
}

/// This device is already in a call for a different scope.
class CallBusyFailure extends Failure {
  const CallBusyFailure([
    super.message = "You're already in a call in another base. Leave it first.",
  ]);
}

/// Ringing everyone was asked again before the two-minute cooldown elapsed.
class RingAllCooldownFailure extends Failure {
  const RingAllCooldownFailure([super.message = 'Wait a couple of minutes']);
}

/// The person joined the call between the tap and the request.
///
/// The sheet controller swallows this. The participant list drops the row.
class NotARingTargetFailure extends Failure {
  const NotARingTargetFailure([
    super.message = 'They are already in the call.',
  ]);
}
