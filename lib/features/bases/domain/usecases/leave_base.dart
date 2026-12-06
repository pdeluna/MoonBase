import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/bases/domain/repositories/base_repository.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';

class LeaveBaseParams {
  const LeaveBaseParams({required this.baseId, required this.userId});

  final BaseId baseId;
  final UserId userId;
}

/// Leaves a base the user doesn't own (owners can't leave yet: trigger #6).
///
/// Deletes the user's shared location in the base first, while they can:
/// rules let a member delete their own location doc only while they're a
/// member, so after leaving only the owner could remove it, and the other
/// members could still read it. If that delete fails, or only queues on this
/// phone (a [NetworkTimeoutFailure]), the user stays in the base and the
/// failure is returned, so a retry starts over.
class LeaveBase implements UseCase<void, LeaveBaseParams> {
  const LeaveBase(this.repo, this.locations);

  final BaseRepository repo;
  final LocationRepository locations;

  @override
  Future<Either<Failure, void>> call(LeaveBaseParams p) async {
    final stopped = await locations.stopSharing(
      baseId: p.baseId,
      uid: p.userId,
    );
    if (stopped.isLeft) return stopped;
    return repo.leaveBase(baseId: p.baseId, userId: p.userId);
  }
}
