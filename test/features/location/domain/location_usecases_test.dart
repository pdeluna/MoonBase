import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_freshness.dart';
import 'package:moonbase_skeleton/features/location/domain/failures/location_failures.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/device_location.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/share_my_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/stop_sharing_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/watch_base_locations.dart';

class _MockLocationRepository extends Mock implements LocationRepository {}

class _MockDeviceLocation extends Mock implements DeviceLocation {}

void main() {
  final baseId = 'base1'.bid;
  final uid = 'bob'.uid;
  final fix = DeviceFix(
    lat: 35.6595,
    lng: 139.7005,
    accuracyM: 12,
    capturedAt: DateTime.utc(2026, 12, 20, 9),
  );

  late _MockLocationRepository repo;
  late _MockDeviceLocation device;

  setUpAll(() {
    registerFallbackValue('fallback'.bid);
    registerFallbackValue('fallback'.uid);
    registerFallbackValue(
      DeviceFix(lat: 0, lng: 0, accuracyM: 0, capturedAt: DateTime.utc(2000)),
    );
  });

  setUp(() {
    repo = _MockLocationRepository();
    device = _MockDeviceLocation();
  });

  Failure leftOf<T>(Either<Failure, T> e) =>
      e.match((f) => f, (_) => fail('expected Left, got Right'));

  group('ShareMyLocation', () {
    late ShareMyLocation useCase;

    setUp(() => useCase = ShareMyLocation(repo, device));

    ShareMyLocationParams params({bool mayAskPermission = true}) =>
        ShareMyLocationParams(
          baseId: baseId,
          uid: uid,
          mayAskPermission: mayAskPermission,
        );

    test('gets a fix, then writes that exact fix', () async {
      when(() => device.currentFix(mayAskPermission: true))
          .thenAnswer((_) async => Right(fix));
      when(() => repo.shareLocation(baseId: baseId, uid: uid, fix: fix))
          .thenAnswer((_) async => const Right(null));

      final result = await useCase(params());

      expect(result.isRight, isTrue);
      verify(() => repo.shareLocation(baseId: baseId, uid: uid, fix: fix))
          .called(1);
    });

    test('a device Left is returned and nothing is written', () async {
      const failures = <Failure>[
        LocationPermissionFailure(),
        LocationPermissionPermanentlyDeniedFailure(),
        LocationServicesOffFailure(),
        LocationFixUnavailableFailure(),
      ];
      for (final failure in failures) {
        when(() => device.currentFix(mayAskPermission: true))
            .thenAnswer((_) async => Left(failure));

        expect(leftOf(await useCase(params())), same(failure));
      }
      verifyNever(
        () => repo.shareLocation(
          baseId: any(named: 'baseId'),
          uid: any(named: 'uid'),
          fix: any(named: 'fix'),
        ),
      );
    });

    test('a write Left is returned unchanged, timeouts included', () async {
      when(() => device.currentFix(mayAskPermission: true))
          .thenAnswer((_) async => Right(fix));
      when(() => repo.shareLocation(baseId: baseId, uid: uid, fix: fix))
          .thenAnswer((_) async => const Left(NetworkTimeoutFailure()));

      expect(leftOf(await useCase(params())), isA<NetworkTimeoutFailure>());
    });

    test('an automatic refresh never lets the device ask for permission',
        () async {
      when(() => device.currentFix(mayAskPermission: false))
          .thenAnswer((_) async => const Left(LocationPermissionFailure()));

      await useCase(params(mayAskPermission: false));

      verify(() => device.currentFix(mayAskPermission: false)).called(1);
      verifyNever(() => device.currentFix(mayAskPermission: true));
    });
  });

  group('StopSharingLocation', () {
    test('deletes the caller\'s doc and returns the repository result',
        () async {
      when(() => repo.stopSharing(baseId: baseId, uid: uid))
          .thenAnswer((_) async => const Left(NetworkTimeoutFailure()));

      final result = await StopSharingLocation(repo)(
        StopSharingLocationParams(baseId: baseId, uid: uid),
      );

      expect(leftOf(result), isA<NetworkTimeoutFailure>());
      verify(() => repo.stopSharing(baseId: baseId, uid: uid)).called(1);
    });
  });

  group('WatchBaseLocations', () {
    test('passes the repository stream through', () async {
      const feed = LocationFeed(
        locations: [],
        freshness: LocationFreshness.cached,
      );
      when(() => repo.watchLocations(baseId: baseId))
          .thenAnswer((_) => Stream.value(feed));

      await expectLater(WatchBaseLocations(repo)(baseId: baseId), emits(feed));
    });
  });
}
