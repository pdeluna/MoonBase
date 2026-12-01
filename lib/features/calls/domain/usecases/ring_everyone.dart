import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_repository.dart';

/// Asks the server to ring every base member who is not in the call.
class RingEveryone implements UseCase<List<RingTargetResult>, RingScope> {
  const RingEveryone(this.repo);

  final RingRepository repo;

  @override
  Future<Either<Failure, List<RingTargetResult>>> call(RingScope scope) {
    return repo.ringEveryone(scope: scope);
  }
}
