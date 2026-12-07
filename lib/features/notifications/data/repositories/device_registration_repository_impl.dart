import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/data/device_registration_store.dart';
import 'package:moonbase_skeleton/features/notifications/data/notification_prefs.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/push_messaging.dart';
import 'package:moonbase_skeleton/features/notifications/data/platform/push_platform.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/device_registration_repository.dart';

class DeviceRegistrationRepositoryImpl implements DeviceRegistrationRepository {
  DeviceRegistrationRepositoryImpl({
    required PushMessaging messaging,
    required DeviceRegistrationStore store,
    required SharedPreferences prefs,
    required PushPlatform platform,
    String Function()? newDeviceId,
  })  : _messaging = messaging,
        _store = store,
        _prefs = prefs,
        _platform = platform,
        _newDeviceId = newDeviceId ?? _uuidV4;

  final PushMessaging _messaging;
  final DeviceRegistrationStore _store;
  final SharedPreferences _prefs;
  final PushPlatform _platform;
  final String Function() _newDeviceId;

  /// Bumped at the start of [unregister]. A [register] that is still in
  /// flight stops after its next await instead of writing or subscribing.
  int _epoch = 0;
  StreamSubscription<String>? _refresh;

  bool get _registers => _platform == PushPlatform.android || _platform == PushPlatform.ios;

  @override
  Future<Either<Failure, void>> register(UserId userId) {
    if (!_registers) return Future.value(const Right(null));
    final epoch = _epoch;
    return guardVoid(() async {
      await _prefs.setBool(notificationTokenDeletePendingKey, false);
      if (epoch != _epoch) return;
      await _messaging.setAutoInitEnabled(true);
      if (epoch != _epoch) return;
      final token = await _messaging.getToken();
      if (epoch != _epoch) return;
      if (token == null || token.isEmpty) {
        throw StateError('missing fcm token');
      }
      final deviceId = await _deviceId();
      if (epoch != _epoch) return;
      await _store.write(
        uid: userId.value,
        deviceId: deviceId,
        token: token,
        platform: _platform.name,
      );
      if (epoch != _epoch) return;
      _listen(userId, epoch);
    });
  }

  @override
  Future<Either<Failure, void>> unregister(UserId userId) async {
    if (!_registers) return const Right(null);
    _epoch += 1;
    final refresh = _refresh;
    _refresh = null;
    await refresh?.cancel();
    final autoInit = await guardVoid(
      () => _messaging.setAutoInitEnabled(false),
    );
    autoInit.match(
      (failure) => debugPrint('auto-init off failed: $failure'),
      (_) {},
    );
    try {
      await _prefs.setBool(notificationTokenDeletePendingKey, true);
    } catch (error, stackTrace) {
      debugPrint('tokenDeletePending failed: $error\n$stackTrace');
    }
    final doc = _deleteDoc(userId);
    final token = _deleteToken();
    final results = await Future.wait([doc, token]);
    return _firstFailure(results);
  }

  @override
  Future<Either<Failure, void>> retryPendingTokenDelete() {
    if (!_registers) return Future.value(const Right(null));
    return guardVoid(() async {
      if (_prefs.getBool(notificationTokenDeletePendingKey) != true) return;
      await _messaging.deleteToken();
      await _prefs.setBool(notificationTokenDeletePendingKey, false);
    });
  }

  void _listen(UserId userId, int epoch) {
    if (epoch != _epoch) return;
    _refresh?.cancel();
    _refresh = _messaging.onTokenRefresh.listen(
      (_) {
        if (epoch != _epoch) return;
        unawaited(_reregister(userId));
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('token refresh failed: $error\n$stackTrace');
      },
    );
  }

  Future<void> _reregister(UserId userId) async {
    final result = await register(userId);
    result.match(
      (failure) => debugPrint('device register failed: $failure'),
      (_) {},
    );
  }

  Future<String> _deviceId() async {
    final existing = _prefs.getString(notificationDeviceIdKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final created = _newDeviceId();
    await _prefs.setString(notificationDeviceIdKey, created);
    return created;
  }

  Future<Either<Failure, void>> _deleteDoc(UserId userId) {
    final deviceId = _prefs.getString(notificationDeviceIdKey);
    if (deviceId == null || deviceId.isEmpty) {
      return Future.value(const Right(null));
    }
    return guardVoid(
      () => _store.delete(uid: userId.value, deviceId: deviceId),
    );
  }

  Future<Either<Failure, void>> _deleteToken() {
    final result = guardVoid(_messaging.deleteToken);
    unawaited(result.then((either) async {
      if (!either.isRight) return;
      try {
        await _prefs.setBool(notificationTokenDeletePendingKey, false);
      } catch (error, stackTrace) {
        debugPrint(
          'clearing tokenDeletePending failed: $error\n$stackTrace',
        );
      }
    }));
    return result;
  }

  Either<Failure, void> _firstFailure(List<Either<Failure, void>> results) {
    for (final result in results) {
      if (result.isLeft) return result;
    }
    return const Right(null);
  }

  static String _uuidV4() => const Uuid().v4();
}
