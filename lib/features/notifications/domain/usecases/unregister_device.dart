import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/device_registration_repository.dart';

class UnregisterDevice implements UseCase<void, UserId> {
  const UnregisterDevice(this._repository);

  final DeviceRegistrationRepository _repository;

  @override
  Future<Either<Failure, void>> call(UserId userId) =>
      _repository.unregister(userId);
}
