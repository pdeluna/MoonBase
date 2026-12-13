import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/bases/domain/repositories/base_repository.dart';

/// One server read. A network failure means delete and leave must not start.
class ConfirmServerReachable implements UseCase<void, BaseId> {
  const ConfirmServerReachable(this.repo);

  final BaseRepository repo;

  @override
  Future<Either<Failure, void>> call(BaseId baseId) =>
      repo.confirmServerReachable(baseId: baseId);
}
