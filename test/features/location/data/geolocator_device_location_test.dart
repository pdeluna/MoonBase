import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/features/location/data/device/geolocator_device_location.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/failures/location_failures.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';

class _MockGeolocator extends Mock implements GeolocatorPlatform {}

void main() {
  final now = DateTime.utc(2026, 12, 20, 12);

  late _MockGeolocator platform;
  late GeolocatorDeviceLocation location;

  setUpAll(() {
    registerFallbackValue(const LocationSettings());
  });

  setUp(() {
    platform = _MockGeolocator();
    location = GeolocatorDeviceLocation(platform: platform, now: () => now);
  });

  Position position({required DateTime at, double accuracy = 8}) => Position(
        latitude: 35.6595,
        longitude: 139.7005,
        timestamp: at,
        accuracy: accuracy,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );

  void servicesOn([bool on = true]) =>
      when(() => platform.isLocationServiceEnabled())
          .thenAnswer((_) async => on);

  void permissionIs(LocationPermission p) =>
      when(() => platform.checkPermission()).thenAnswer((_) async => p);

  void positionAnswers(Future<Position> Function() answer) => when(
        () => platform.getCurrentPosition(
          locationSettings: any(named: 'locationSettings'),
        ),
      ).thenAnswer((_) => answer());

  void timesOut() =>
      positionAnswers(() async => throw TimeoutException('no fix'));

  void noRecentFix() =>
      when(() => platform.getLastKnownPosition()).thenAnswer((_) async => null);

  Failure leftOf(Either<Failure, DeviceFix> e) =>
      e.match((f) => f, (_) => fail('expected Left, got Right'));

  DeviceFix rightOf(Either<Failure, DeviceFix> e) =>
      e.match((f) => fail('expected Right, got $f'), (r) => r);

  test('services off: LocationServicesOffFailure, permission untouched',
      () async {
    servicesOn(false);

    final result = await location.currentFix(mayAskPermission: true);

    expect(leftOf(result), isA<LocationServicesOffFailure>());
    verifyNever(() => platform.checkPermission());
    verifyNever(() => platform.requestPermission());
  });

  test('granted: the fix carries the position\'s own time, in UTC', () async {
    servicesOn();
    permissionIs(LocationPermission.whileInUse);
    noRecentFix();
    final taken = now.subtract(const Duration(seconds: 3));
    positionAnswers(() async => position(at: taken, accuracy: 15));

    final fix = rightOf(await location.currentFix(mayAskPermission: false));

    expect(
      fix,
      DeviceFix(
        lat: 35.6595,
        lng: 139.7005,
        accuracyM: 15,
        capturedAt: taken,
      ),
    );
    expect(fix.capturedAt.isUtc, isTrue);
  });

  test('asks for high accuracy with the policy time limit', () async {
    servicesOn();
    permissionIs(LocationPermission.always);
    noRecentFix();
    positionAnswers(() async => position(at: now));

    await location.currentFix(mayAskPermission: false);

    final settings = verify(
      () => platform.getCurrentPosition(
        locationSettings: captureAny(named: 'locationSettings'),
      ),
    ).captured.single as LocationSettings;
    expect(settings.accuracy, LocationAccuracy.high);
    expect(settings.timeLimit, kFixTimeLimit);
  });

  group('permission', () {
    test('denied and allowed to ask: asks once, then gets the fix', () async {
      servicesOn();
      permissionIs(LocationPermission.denied);
      noRecentFix();
      when(() => platform.requestPermission())
          .thenAnswer((_) async => LocationPermission.whileInUse);
      positionAnswers(() async => position(at: now));

      rightOf(await location.currentFix(mayAskPermission: true));

      verify(() => platform.requestPermission()).called(1);
    });

    test('denied and not allowed to ask: fails without a dialog', () async {
      servicesOn();
      permissionIs(LocationPermission.denied);

      final result = await location.currentFix(mayAskPermission: false);

      expect(leftOf(result), isA<LocationPermissionFailure>());
      verifyNever(() => platform.requestPermission());
    });

    test('asked and refused: LocationPermissionFailure', () async {
      servicesOn();
      permissionIs(LocationPermission.denied);
      when(() => platform.requestPermission())
          .thenAnswer((_) async => LocationPermission.denied);

      final result = await location.currentFix(mayAskPermission: true);

      expect(leftOf(result), isA<LocationPermissionFailure>());
    });

    test('denied forever: permanently denied, and never asks', () async {
      servicesOn();
      permissionIs(LocationPermission.deniedForever);

      final result = await location.currentFix(mayAskPermission: true);

      expect(leftOf(result), isA<LocationPermissionPermanentlyDeniedFailure>());
      verifyNever(() => platform.requestPermission());
    });
  });

  group('timeouts (A4)', () {
    setUp(() {
      servicesOn();
      permissionIs(LocationPermission.whileInUse);
    });

    test('a last-known fix within the limit is used and GPS stays off',
        () async {
      final taken = now.subtract(kLastKnownMaxAge);
      when(() => platform.getLastKnownPosition())
          .thenAnswer((_) async => position(at: taken));

      final fix = rightOf(await location.currentFix(mayAskPermission: false));

      expect(fix.capturedAt, taken);
      verifyNever(
        () => platform.getCurrentPosition(
          locationSettings: any(named: 'locationSettings'),
        ),
      );
    });

    test('an older last-known fix is refused', () async {
      timesOut();
      when(() => platform.getLastKnownPosition()).thenAnswer(
        (_) async => position(
          at: now.subtract(kLastKnownMaxAge + const Duration(seconds: 1)),
        ),
      );

      final result = await location.currentFix(mayAskPermission: false);

      expect(leftOf(result), isA<LocationFixUnavailableFailure>());
    });

    test('no last-known fix: unavailable, never a network timeout', () async {
      timesOut();
      when(() => platform.getLastKnownPosition()).thenAnswer((_) async => null);

      final failure =
          leftOf(await location.currentFix(mayAskPermission: false));

      expect(failure, isA<LocationFixUnavailableFailure>());
      expect(failure, isNot(isA<NetworkTimeoutFailure>()));
    });
  });

  test('services switched off during the fix: LocationServicesOffFailure',
      () async {
    servicesOn();
    permissionIs(LocationPermission.whileInUse);
    noRecentFix();
    positionAnswers(
      () async => throw const LocationServiceDisabledException(),
    );

    final result = await location.currentFix(mayAskPermission: false);

    expect(leftOf(result), isA<LocationServicesOffFailure>());
  });

  test('iOS live fixes stay while-in-use and keep updating in the background',
      () {
    final ios = GeolocatorDeviceLocation(platform: platform, ios: true);
    LocationSettings? settings;
    when(
      () => platform.getPositionStream(
        locationSettings: any(named: 'locationSettings'),
      ),
    ).thenAnswer((invocation) {
      settings =
          invocation.namedArguments[#locationSettings] as LocationSettings?;
      return const Stream<Position>.empty();
    });

    ios.watchFixes();

    final apple = settings! as AppleSettings;
    expect(apple.accuracy, LocationAccuracy.medium);
    expect(apple.distanceFilter, kLiveDistanceFilterM);
    expect(apple.allowBackgroundLocationUpdates, isTrue);
    expect(apple.showBackgroundLocationIndicator, isTrue);
    expect(apple.pauseLocationUpdatesAutomatically, isFalse);
  });

  test('Android live fixes do not start geolocator\'s foreground service', () {
    LocationSettings? settings;
    when(
      () => platform.getPositionStream(
        locationSettings: any(named: 'locationSettings'),
      ),
    ).thenAnswer((invocation) {
      settings =
          invocation.namedArguments[#locationSettings] as LocationSettings?;
      return const Stream<Position>.empty();
    });

    location.watchFixes();

    final android = settings! as AndroidSettings;
    expect(android.accuracy, LocationAccuracy.medium);
    expect(android.distanceFilter, 0);
    expect(android.intervalDuration, kLiveShareWriteGap);
    expect(android.foregroundNotificationConfig, isNull);

    location.watchFixes(interval: const Duration(minutes: 1));
    final short = settings! as AndroidSettings;
    expect(short.intervalDuration, const Duration(minutes: 1));
    expect(short.distanceFilter, 0);
  });
}
