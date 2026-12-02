import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';

/// Rings for one call. Clients read the docs and ask `ringCall` to write.
abstract class RingRepository {
  Stream<List<MemberRing>> watchRings(RingScope scope);

  Future<Either<Failure, List<RingTargetResult>>> ringMember({
    required RingScope scope,
    required UserId userId,
  });

  Future<Either<Failure, List<RingTargetResult>>> ringEveryone({
    required RingScope scope,
  });

  Future<Either<Failure, List<RingTargetResult>>> cancelRing({
    required RingScope scope,
    required UserId userId,
  });
}
