import 'package:moonbase_skeleton/core/failure.dart';

// OS-side location problems. Only these offer a settings button (D5).
// A Firestore rules denial stays PermissionDeniedFailure, with no settings.
// A GPS timeout is LocationFixUnavailableFailure, never
// NetworkTimeoutFailure (A4): that one means "saved on this phone".

/// The user said no to location this time. Asking again can still work.
class LocationPermissionFailure extends Failure {
  const LocationPermissionFailure([
    super.message = 'MoonBase needs location access to share where you are.',
  ]);
}

/// The user said no for good. Only the phone's app settings can undo it.
class LocationPermissionPermanentlyDeniedFailure extends Failure {
  const LocationPermissionPermanentlyDeniedFailure([
    super.message =
        'Location access is off for MoonBase. Turn it on in Settings.',
  ]);
}

/// Location services are off for the whole phone.
class LocationServicesOffFailure extends Failure {
  const LocationServicesOffFailure([
    super.message = 'Location is off on this phone. Turn it on to share.',
  ]);
}

/// Permission is fine but no usable fix arrived in time.
class LocationFixUnavailableFailure extends Failure {
  const LocationFixUnavailableFailure([
    super.message = "Couldn't find your location. Try again in a moment.",
  ]);
}
