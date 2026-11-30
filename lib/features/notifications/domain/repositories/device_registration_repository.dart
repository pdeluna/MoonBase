import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';

/// Registers this install for push while a user is signed in.
///
/// Android only. iOS returns success and does nothing.
abstract class DeviceRegistrationRepository {
  Future<Either<Failure, void>> register(UserId userId);

  Future<Either<Failure, void>> unregister(UserId userId);

  /// Deletes the FCM token when a previous sign-out could not.
  ///
  /// No-op when `notifications.tokenDeletePending` is unset. Does not need
  /// a signed-in user.
  Future<Either<Failure, void>> retryPendingTokenDelete();
}
