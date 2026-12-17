import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';

/// Port for this phone's location services.
abstract class DeviceLocation {
  /// One fix from this phone.
  ///
  /// With [mayAskPermission] false, never shows the OS prompt: an automatic
  /// refresh must not pop a dialog. It fails with
  /// [LocationPermissionFailure] instead.
  ///
  /// Lefts are the location failures in `location_failures.dart`, never
  /// [NetworkTimeoutFailure] (A4).
  Future<Either<Failure, DeviceFix>> currentFix({
    required bool mayAskPermission,
  });

  /// Fixes while live sharing is on. About 100 m, and only after the device
  /// has moved [kLiveDistanceFilterM]. The caller throttles writes.
  Stream<DeviceFix> watchFixes();
}
