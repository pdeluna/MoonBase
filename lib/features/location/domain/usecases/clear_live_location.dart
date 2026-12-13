import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/stop_sharing_location.dart';

/// Removes `liveUntil`. The location doc stays, so sharing stays on.
class ClearLiveLocation implements UseCase<void, StopSharingLocationParams> {
  const ClearLiveLocation(this.repo);

  final LocationRepository repo;

  @override
  Future<Either<Failure, void>> call(StopSharingLocationParams p) =>
      repo.clearLiveUntil(baseId: p.baseId, uid: p.uid);
}
