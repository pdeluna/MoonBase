import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/device_registration_repository.dart';
import 'package:moonbase_skeleton/features/notifications/domain/usecases/unregister_device.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/unregister_current_device.dart';

void main() {
  test('reads the signed-in uid when the hook runs', () async {
    UserId? current;
    final seen = <UserId>[];

    Future<void> run() {
      return unregisterCurrentDevice(
        readUserId: () => current,
        unregister: _Unregister(seen),
      );
    }

    await run();
    expect(seen, isEmpty);

    current = const UserId('alice');
    await run();
    expect(seen, [const UserId('alice')]);
  });
}

class _Unregister extends UnregisterDevice {
  _Unregister(this.seen) : super(const _UnusedRepository());

  final List<UserId> seen;

  @override
  Future<Either<Failure, void>> call(UserId userId) async {
    seen.add(userId);
    return const Right(null);
  }
}

class _UnusedRepository implements DeviceRegistrationRepository {
  const _UnusedRepository();

  @override
  Future<Either<Failure, void>> register(UserId userId) {
    throw UnimplementedError();
  }

  @override
  Future<Either<Failure, void>> unregister(UserId userId) {
    throw UnimplementedError();
  }

  @override
  Future<Either<Failure, void>> retryPendingTokenDelete() {
    throw UnimplementedError();
  }
}
