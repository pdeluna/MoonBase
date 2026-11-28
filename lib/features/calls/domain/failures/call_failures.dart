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
    super.message =
        "You're already in a call in another base. Leave it first.",
  ]);
}
