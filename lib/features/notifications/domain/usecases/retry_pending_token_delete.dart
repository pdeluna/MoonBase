import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/device_registration_repository.dart';

class RetryPendingTokenDelete implements UseCase<void, NoParams> {
  const RetryPendingTokenDelete(this._repository);

  final DeviceRegistrationRepository _repository;

  @override
  Future<Either<Failure, void>> call(NoParams params) =>
      _repository.retryPendingTokenDelete();
}
