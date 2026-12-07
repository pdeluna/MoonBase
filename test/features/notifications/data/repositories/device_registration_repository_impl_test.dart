import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/data/device_registration_fields.dart';
import 'package:moonbase_skeleton/features/notifications/data/device_registration_store.dart';
import 'package:moonbase_skeleton/features/notifications/data/notification_prefs.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/push_messaging.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/push_platform.dart';
import 'package:moonbase_skeleton/features/notifications/data/repositories/device_registration_repository_impl.dart';

const _alice = UserId('alice');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePushMessaging messaging;
  late FakeDeviceStore store;
  late SharedPreferences prefs;

  Future<DeviceRegistrationRepositoryImpl> repo({
    PushPlatform platform = PushPlatform.android,
    Map<String, Object> initial = const {},
  }) async {
    SharedPreferences.setMockInitialValues(initial);
    prefs = await SharedPreferences.getInstance();
    messaging = FakePushMessaging();
    store = FakeDeviceStore();
    return DeviceRegistrationRepositoryImpl(
      messaging: messaging,
      store: store,
      prefs: prefs,
      platform: platform,
      newDeviceId: () => 'device-1',
    );
  }

  test('register writes the token and keeps the same device id', () async {
    final repository = await repo();

    await repository.register(_alice);
    await repository.register(_alice);

    expect(store.writes, hasLength(2));
    expect(store.writes.every((write) => write.deviceId == 'device-1'), isTrue);
    expect(store.writes.every((write) => write.token == 'token-1'), isTrue);
    expect(
      store.writes.every((write) => write.platform == PushPlatform.android.name),
      isTrue,
    );
    expect(prefs.getString(notificationDeviceIdKey), 'device-1');
    expect(messaging.listeners, 1);
  });

  test('register clears a pending token delete and does not delete the token',
      () async {
    final repository = await repo(
      initial: {notificationTokenDeletePendingKey: true},
    );

    await repository.register(_alice);

    expect(messaging.deleteTokens, 0);
    expect(prefs.getBool(notificationTokenDeletePendingKey), isFalse);
    expect(store.writes, hasLength(1));
  });

  test('getToken completing after unregister writes nothing', () async {
    final repository = await repo();
    final gate = Completer<String?>();
    messaging.pendingToken = gate.future;

    final registering = repository.register(_alice);
    await pumpEventQueue();
    expect(messaging.autoInitLog, [true]);

    final unregistering = repository.unregister(_alice);
    await pumpEventQueue();
    gate.complete('late-token');
    await registering;
    await unregistering;

    expect(store.writes, isEmpty);
    expect(messaging.autoInitLog, [true, false]);
    expect(messaging.autoInit, isFalse);
    expect(messaging.listeners, 0);
  });

  test('a hung doc delete still deletes the token and clears the flag',
      () async {
    final repository = await repo();
    await repository.register(_alice);
    final hung = Completer<void>();
    store.deleteGate = hung.future;

    final unregistering = repository.unregister(_alice);
    await pumpEventQueue();

    expect(messaging.deleteTokens, 1);
    expect(prefs.getBool(notificationTokenDeletePendingKey), isFalse);
    expect(store.deletes, 1);

    hung.complete();
    await unregistering;
  });

  test('a failed token delete leaves the pending flag set', () async {
    final repository = await repo();
    await repository.register(_alice);
    messaging.deleteError = StateError('offline');

    await repository.unregister(_alice);

    expect(prefs.getBool(notificationTokenDeletePendingKey), isTrue);
  });

  test('a refresh during unregister writes nothing', () async {
    final repository = await repo();
    await repository.register(_alice);
    expect(store.writes, hasLength(1));

    final hung = Completer<void>();
    store.deleteGate = hung.future;
    final unregistering = repository.unregister(_alice);
    await pumpEventQueue();
    messaging.refresh.add('next-token');
    await pumpEventQueue();

    expect(store.writes, hasLength(1));
    expect(messaging.listeners, 0);

    hung.complete();
    await unregistering;
  });

  test('retry deletes the token and clears the flag', () async {
    final repository = await repo(
      initial: {notificationTokenDeletePendingKey: true},
    );

    await repository.retryPendingTokenDelete();

    expect(messaging.deleteTokens, 1);
    expect(prefs.getBool(notificationTokenDeletePendingKey), isFalse);
  });

  test('retry does nothing when the flag is unset', () async {
    final repository = await repo();

    await repository.retryPendingTokenDelete();

    expect(messaging.deleteTokens, 0);
  });

  test('iOS registers with platform ios', () async {
    final repository = await repo(platform: PushPlatform.ios);

    await repository.register(_alice);

    expect(store.writes, hasLength(1));
    expect(store.writes.single.platform, PushPlatform.ios.name);
    expect(messaging.autoInitLog, [true]);
  });

  test('other platforms register and unregister do nothing', () async {
    final repository = await repo(
      platform: PushPlatform.other,
      initial: {notificationTokenDeletePendingKey: true},
    );

    await repository.register(_alice);
    await repository.unregister(_alice);
    await repository.retryPendingTokenDelete();

    expect(messaging.autoInitLog, isEmpty);
    expect(messaging.deleteTokens, 0);
    expect(store.writes, isEmpty);
    expect(prefs.getBool(notificationTokenDeletePendingKey), isTrue);
  });

  test('device doc fields are the registration shape', () {
    final fields = deviceRegistrationFields(
      platform: PushPlatform.ios.name,
      token: 'token-1',
    );

    expect(fields['platform'], PushPlatform.ios.name);
    expect(fields['fcmToken'], 'token-1');
    expect(fields['schemaVersion'], 1);
    expect(fields['updatedAt'], isA<FieldValue>());
    expect(fields.keys, [
      'platform',
      'fcmToken',
      'updatedAt',
      'schemaVersion',
    ]);
  });
}

class FakePushMessaging implements PushMessaging {
  final autoInitLog = <bool>[];
  late final StreamController<String> refresh =
      StreamController<String>.broadcast(
    onListen: () => listeners += 1,
    onCancel: () => listeners -= 1,
  );
  var autoInit = false;
  var deleteTokens = 0;
  var listeners = 0;
  var token = 'token-1';
  Future<String?>? pendingToken;
  Object? deleteError;

  @override
  Future<void> setAutoInitEnabled(bool enabled) async {
    autoInit = enabled;
    autoInitLog.add(enabled);
  }

  @override
  Future<String?> getToken() {
    final pending = pendingToken;
    if (pending != null) return pending;
    return Future.value(token);
  }

  @override
  Future<void> deleteToken() async {
    deleteTokens += 1;
    final error = deleteError;
    if (error != null) throw error;
  }

  @override
  Stream<String> get onTokenRefresh {
    return refresh.stream;
  }
}

class FakeDeviceStore implements DeviceRegistrationStore {
  final writes = <_Write>[];
  var deletes = 0;
  Future<void>? deleteGate;

  @override
  Future<void> write({
    required String uid,
    required String deviceId,
    required String token,
    required String platform,
  }) async {
    writes.add(_Write(uid, deviceId, token, platform));
  }

  @override
  Future<void> delete({
    required String uid,
    required String deviceId,
  }) {
    deletes += 1;
    return deleteGate ?? Future<void>.value();
  }
}

class _Write {
  const _Write(this.uid, this.deviceId, this.token, this.platform);
  final String uid;
  final String deviceId;
  final String token;
  final String platform;
}
