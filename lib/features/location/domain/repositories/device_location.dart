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

  /// Fixes while live sharing is on.
  ///
  /// Android asks about every [interval] at balanced accuracy (~100 m), with
  /// no distance filter, so a still phone still produces a fix. iOS keeps a
  /// 100 m filter and reports movement only; [interval] is ignored there.
  /// The caller throttles writes.
  Stream<DeviceFix> watchFixes({Duration? interval});
}
