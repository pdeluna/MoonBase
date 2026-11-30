import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/device_registration_repository.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/notification_permission.dart';
import 'package:moonbase_skeleton/features/notifications/domain/usecases/register_device.dart';
import 'package:moonbase_skeleton/features/notifications/domain/usecases/retry_pending_token_delete.dart';
import 'package:moonbase_skeleton/features/notifications/domain/usecases/unregister_device.dart';

/// Overridden in `main.dart` from the auth session.
///
/// Loading and error stay loading and error. Only [AsyncData] is a
/// settled user.
final signedInUserIdProvider = Provider<AsyncValue<UserId?>>((ref) {
  throw UnimplementedError('Override signedInUserIdProvider in main.dart');
});

final deviceRegistrationRepositoryProvider =
    Provider<DeviceRegistrationRepository>((ref) {
  throw UnimplementedError(
    'Provide DeviceRegistrationRepository in main.dart',
  );
});

final notificationPermissionProvider = Provider<NotificationPermission>((ref) {
  throw UnimplementedError('Provide NotificationPermission in main.dart');
});

final registerDeviceProvider = Provider(
  (ref) => RegisterDevice(ref.read(deviceRegistrationRepositoryProvider)),
);

final unregisterDeviceProvider = Provider(
  (ref) => UnregisterDevice(ref.read(deviceRegistrationRepositoryProvider)),
);

final retryPendingTokenDeleteProvider = Provider(
  (ref) => RetryPendingTokenDelete(
    ref.read(deviceRegistrationRepositoryProvider),
  ),
);

/// How long a sign-in waits for an in-flight token delete before registering.
const pendingTokenDeleteWait = Duration(seconds: 10);

/// Watched once from [App]. Does not block the frame.
///
/// The first settled signed-in user registers, which clears
/// `tokenDeletePending` without deleting the token. A settled signed-out
/// user retries that delete. A sign-in that arrives during the retry waits
/// [pendingTokenDeleteWait], then registers, and registers again if the
/// retry later succeeds. A later [AsyncData] with the same uid does not
/// register again.
final deviceRegistrationProvider = Provider<void>((ref) {
  Future<Either<Failure, void>>? retry;

  Future<void> registerUser(UserId userId) async {
    final result = await ref.read(registerDeviceProvider)(userId);
    result.match(
      (failure) => debugPrint('device register failed: $failure'),
      (_) {},
    );
  }

  Future<void> onSignedIn(UserId userId) async {
    final inFlight = retry;
    var timedOut = false;
    if (inFlight != null) {
      try {
        await inFlight.timeout(pendingTokenDeleteWait);
      } on TimeoutException {
        timedOut = true;
      } catch (error, stackTrace) {
        debugPrint('pending token delete failed: $error\n$stackTrace');
      }
    }
    final current = ref.read(signedInUserIdProvider).asData?.value;
    if (current != userId) return;
    await registerUser(userId);
    if (!timedOut || inFlight == null) return;
    unawaited(inFlight.then((result) async {
      if (!result.isRight) return;
      final still = ref.read(signedInUserIdProvider).asData?.value;
      if (still != userId) return;
      await registerUser(userId);
    }));
  }

  Future<void> onSignedOut() async {
    if (retry != null) return;
    final future = ref.read(retryPendingTokenDeleteProvider)(const NoParams());
    retry = future;
    try {
      final result = await future;
      result.match(
        (failure) => debugPrint('pending token delete failed: $failure'),
        (_) {},
      );
    } finally {
      if (identical(retry, future)) retry = null;
    }
  }

  ref.listen<AsyncValue<UserId?>>(
    signedInUserIdProvider,
    (previous, next) {
      if (next is! AsyncData<UserId?>) return;
      final userId = next.value;
      if (previous is AsyncData<UserId?> && previous.value == userId) return;
      if (userId == null) {
        unawaited(onSignedOut());
      } else {
        unawaited(onSignedIn(userId));
      }
    },
    fireImmediately: true,
  );
});
