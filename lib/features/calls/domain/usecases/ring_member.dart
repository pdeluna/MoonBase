import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_repository.dart';

class RingMemberParams {
  const RingMemberParams({required this.scope, required this.userId});

  final RingScope scope;
  final UserId userId;
}

/// Asks the server to ring one member who is not in the call.
class RingMember implements UseCase<List<RingTargetResult>, RingMemberParams> {
  const RingMember(this.repo);

  final RingRepository repo;

  @override
  Future<Either<Failure, List<RingTargetResult>>> call(
    RingMemberParams params,
  ) {
    return repo.ringMember(scope: params.scope, userId: params.userId);
  }
}
