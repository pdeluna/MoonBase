import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';

class AskLocationUpdateParams {
  const AskLocationUpdateParams({required this.baseId, required this.uid});

  final BaseId baseId;
  final UserId uid;
}

/// Asks the other members who are sharing to send a fresh fix.
class AskLocationUpdate implements UseCase<void, AskLocationUpdateParams> {
  const AskLocationUpdate(this.repo);

  final LocationRepository repo;

  @override
  Future<Either<Failure, void>> call(AskLocationUpdateParams params) =>
      repo.askForUpdate(baseId: params.baseId, uid: params.uid);
}
