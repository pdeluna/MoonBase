import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';

class StopSharingLocationParams {
  const StopSharingLocationParams({required this.baseId, required this.uid});

  final BaseId baseId;
  final UserId uid;
}

/// Deletes the caller's doc. No confirmation and no device call: turning
/// sharing off must work even with location services off.
class StopSharingLocation
    implements UseCase<void, StopSharingLocationParams> {
  const StopSharingLocation(this.repo);

  final LocationRepository repo;

  @override
  Future<Either<Failure, void>> call(StopSharingLocationParams p) =>
      repo.stopSharing(baseId: p.baseId, uid: p.uid);
}
