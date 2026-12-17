import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';

class PublishLocationParams {
  const PublishLocationParams({
    required this.baseId,
    required this.uid,
    required this.fix,
    this.liveUntil,
  });

  final BaseId baseId;
  final UserId uid;
  final DeviceFix fix;

  /// Kept on the doc while this share is live.
  final DateTime? liveUntil;
}

/// Writes a fix the caller already has. Live updates use this so a stream
/// event does not take a second GPS reading.
class PublishLocation implements UseCase<void, PublishLocationParams> {
  const PublishLocation(this.repo);

  final LocationRepository repo;

  @override
  Future<Either<Failure, void>> call(PublishLocationParams p) =>
      repo.shareLocation(
        baseId: p.baseId,
        uid: p.uid,
        fix: p.fix,
        liveUntil: p.liveUntil,
      );
}
