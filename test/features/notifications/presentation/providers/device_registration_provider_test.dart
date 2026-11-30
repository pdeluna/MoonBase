import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/data/device_registration_store.dart';
import 'package:moonbase_skeleton/features/notifications/data/notification_prefs.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/push_messaging.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/push_platform.dart';
import 'package:moonbase_skeleton/features/notifications/data/repositories/device_registration_repository_impl.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/device_registration_repository.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';

const _alice = UserId('alice');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('signed in at start clears the flag and registers', () async {
    final harness = await _Harness.start(
      const AsyncData(_alice),
      initial: {notificationTokenDeletePendingKey: true},
    );

    harness.container.read(deviceRegistrationProvider);
    await pumpEventQueue();

    expect(harness.prefs.getBool(notificationTokenDeletePendingKey), isFalse);
    expect(harness.messaging.deleteTokens, 0);
    expect(harness.store.writes, 1);
  });

  test('signed out at start retries and clears the flag', () async {
    final harness = await _Harness.start(
      const AsyncData<UserId?>(null),
      initial: {notificationTokenDeletePendingKey: true},
    );

    harness.container.read(deviceRegistrationProvider);
    await pumpEventQueue();

    expect(harness.messaging.deleteTokens, 1);
    expect(harness.prefs.getBool(notificationTokenDeletePendingKey), isFalse);
    expect(harness.store.writes, 0);
  });

  test('sign-in during a hung retry registers after 10 seconds', () {
    fakeAsync((async) {
      final retry = Completer<Either<Failure, void>>();
      final repo = _CountingRepository(retry.future);
      final users = StateProvider<AsyncValue<UserId?>>(
        (ref) => const AsyncData<UserId?>(null),
      );
      final container = ProviderContainer(
        overrides: [
          signedInUserIdProvider.overrideWith((ref) => ref.watch(users)),
          deviceRegistrationRepositoryProvider.overrideWithValue(repo),
        ],
      );

      container.read(deviceRegistrationProvider);
      async.flushMicrotasks();
      expect(repo.retries, 1);
      expect(repo.registers, 0);

      container.read(users.notifier).state = const AsyncData(_alice);
      async.elapse(const Duration(seconds: 9));
      async.flushMicrotasks();
      expect(repo.registers, 0);

      async.elapse(const Duration(seconds: 1));
      async.flushMicrotasks();
      expect(repo.registers, 1);

      retry.complete(const Left<Failure, void>(NetworkFailure('offline')));
      async.flushMicrotasks();
      expect(repo.registers, 1);
      container.dispose();
    });
  });

  test('a late retry success registers again', () {
    fakeAsync((async) {
      final retry = Completer<Either<Failure, void>>();
      final repo = _CountingRepository(retry.future);
      final users = StateProvider<AsyncValue<UserId?>>(
        (ref) => const AsyncData<UserId?>(null),
      );
      final container = ProviderContainer(
        overrides: [
          signedInUserIdProvider.overrideWith((ref) => ref.watch(users)),
          deviceRegistrationRepositoryProvider.overrideWithValue(repo),
        ],
      );

      container.read(deviceRegistrationProvider);
      async.flushMicrotasks();
      container.read(users.notifier).state = const AsyncData(_alice);
      async.elapse(pendingTokenDeleteWait);
      async.flushMicrotasks();
      expect(repo.registers, 1);

      retry.complete(const Right<Failure, void>(null));
      async.flushMicrotasks();
      expect(repo.registers, 2);
      container.dispose();
    });
  });

  test('a same-uid re-emit does not register again', () {
    fakeAsync((async) {
      final repo = _CountingRepository(
        Future.value(const Right<Failure, void>(null)),
      );
      final users = StateProvider<AsyncValue<UserId?>>(
        (ref) => const AsyncData(_alice),
      );
      final container = ProviderContainer(
        overrides: [
          signedInUserIdProvider.overrideWith((ref) => ref.watch(users)),
          deviceRegistrationRepositoryProvider.overrideWithValue(repo),
        ],
      );

      container.read(deviceRegistrationProvider);
      async.flushMicrotasks();
      expect(repo.registers, 1);

      container.read(users.notifier).state =
          const AsyncLoading<UserId?>().copyWithPrevious(
        const AsyncData<UserId?>(_alice),
      );
      async.flushMicrotasks();
      expect(repo.registers, 1);
      container.dispose();
    });
  });
}

class _Harness {
  _Harness(this.container, this.prefs, this.messaging, this.store);

  final ProviderContainer container;
  final SharedPreferences prefs;
  final _Messaging messaging;
  final _Store store;

  static Future<_Harness> start(
    AsyncValue<UserId?> user, {
    required Map<String, Object> initial,
  }) async {
    SharedPreferences.setMockInitialValues(initial);
    final prefs = await SharedPreferences.getInstance();
    final messaging = _Messaging();
    final store = _Store();
    final repository = DeviceRegistrationRepositoryImpl(
      messaging: messaging,
      store: store,
      prefs: prefs,
      platform: PushPlatform.android,
      newDeviceId: () => 'device-1',
    );
    final users = StateProvider<AsyncValue<UserId?>>((ref) => user);
    final container = ProviderContainer(
      overrides: [
        signedInUserIdProvider.overrideWith((ref) => ref.watch(users)),
        deviceRegistrationRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    return _Harness(container, prefs, messaging, store);
  }
}

class _CountingRepository implements DeviceRegistrationRepository {
  _CountingRepository(this._retry);

  final Future<Either<Failure, void>> _retry;
  var registers = 0;
  var retries = 0;

  @override
  Future<Either<Failure, void>> register(UserId userId) async {
    registers += 1;
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> unregister(UserId userId) async {
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> retryPendingTokenDelete() {
    retries += 1;
    return _retry;
  }
}

class _Messaging implements PushMessaging {
  var deleteTokens = 0;

  @override
  Future<void> setAutoInitEnabled(bool enabled) async {}

  @override
  Future<String?> getToken() async => 'token-1';

  @override
  Future<void> deleteToken() async {
    deleteTokens += 1;
  }

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
}

class _Store implements DeviceRegistrationStore {
  var writes = 0;

  @override
  Future<void> write({
    required String uid,
    required String deviceId,
    required String token,
    required String platform,
  }) async {
    writes += 1;
  }

  @override
  Future<void> delete({
    required String uid,
    required String deviceId,
  }) async {}
}
