import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/device_location.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';

class ShareMyLocationParams {
  const ShareMyLocationParams({
    required this.baseId,
    required this.uid,
    required this.mayAskPermission,
    this.liveUntil,
  });

  final BaseId baseId;
  final UserId uid;

  /// Kept on the doc while this share is live. A null omits the field.
  final DateTime? liveUntil;

  /// True when the user acted (turned sharing on, pulled to refresh).
  /// False for automatic refreshes, which must never show the OS prompt.
  final bool mayAskPermission;
}

/// Gets a fix, then writes it. No fix, no write. Returns the fix that was
/// written, so a live session can anchor movement to that point.
class ShareMyLocation implements UseCase<DeviceFix, ShareMyLocationParams> {
  const ShareMyLocation(this.repo, this.device);

  final LocationRepository repo;
  final DeviceLocation device;

  @override
  Future<Either<Failure, DeviceFix>> call(ShareMyLocationParams p) async {
    final fix = await device.currentFix(mayAskPermission: p.mayAskPermission);
    switch (fix) {
      case Left(:final value):
        return Left(value);
      case Right(:final value):
        final written = p.liveUntil == null
            ? await repo.shareLocation(
                baseId: p.baseId,
                uid: p.uid,
                fix: value,
              )
            : await repo.shareLocation(
                baseId: p.baseId,
                uid: p.uid,
                fix: value,
                liveUntil: p.liveUntil,
              );
        return written.match((failure) => Left(failure), (_) => Right(value));
    }
  }
}
