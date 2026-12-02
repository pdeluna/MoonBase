import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_repository.dart';

class CancelRingParams {
  const CancelRingParams({required this.scope, required this.userId});

  final RingScope scope;
  final UserId userId;
}

/// Asks the server to cancel one person's ring.
class CancelRing implements UseCase<List<RingTargetResult>, CancelRingParams> {
  const CancelRing(this.repo);

  final RingRepository repo;

  @override
  Future<Either<Failure, List<RingTargetResult>>> call(
      CancelRingParams params) {
    return repo.cancelRing(scope: params.scope, userId: params.userId);
  }
}
