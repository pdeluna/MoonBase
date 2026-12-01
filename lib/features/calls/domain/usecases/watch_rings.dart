import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_repository.dart';

/// Live ring docs for one call. A thin forward, like the live-call watch.
class WatchRings {
  const WatchRings(this.repo);

  final RingRepository repo;

  Stream<List<MemberRing>> call(RingScope scope) => repo.watchRings(scope);
}
