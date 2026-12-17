import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/failures/location_failures.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/share_my_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/stop_sharing_location.dart';
import 'package:moonbase_skeleton/features/location/presentation/controllers/location_actions_controller.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_auto_refresher.dart';

final _sharedFix = DeviceFix(
  lat: 0,
  lng: 0,
  accuracyM: 1,
  capturedAt: DateTime.utc(2026, 1, 1),
);

class _MockShare extends Mock implements ShareMyLocation {}

class _MockStop extends Mock implements StopSharingLocation {}

void main() {
  final baseId = 'base1'.bid;
  final otherBase = 'base2'.bid;
  final uid = 'bob'.uid;

  late _MockShare share;
  late _MockStop stop;

  setUpAll(() {
    registerFallbackValue(
      ShareMyLocationParams(baseId: baseId, uid: uid, mayAskPermission: false),
    );
    registerFallbackValue(StopSharingLocationParams(baseId: baseId, uid: uid));
  });

  setUp(() {
    share = _MockShare();
    stop = _MockStop();
  });

  ShareMyLocationParams lastShare() =>
      verify(() => share(captureAny())).captured.last as ShareMyLocationParams;

  group('LocationActionsController', () {
    late LocationActionsController controller;

    setUp(() {
      controller = LocationActionsController(
        baseId: baseId,
        uid: uid,
        share: share,
        stop: stop,
      );
    });

    tearDown(() => controller.dispose());

    test('turning on may ask for permission; success shows no notice',
        () async {
      when(() => share(any())).thenAnswer((_) async => Right(_sharedFix));

      await controller.turnOn();

      final p = lastShare();
      expect(p.baseId, baseId);
      expect(p.uid, uid);
      expect(p.mayAskPermission, isTrue);
      expect(controller.state.busy, isFalse);
      expect(controller.state.notice, isNull);
    });

    test('a timed-out write is a "queued" notice, not a failure (A3)',
        () async {
      when(() => share(any()))
          .thenAnswer((_) async => const Left(NetworkTimeoutFailure()));

      await controller.turnOn();

      expect(controller.state.notice!.kind, LocationNoticeKind.queued);
    });

    test('a real failure is a "failed" notice carrying the failure', () async {
      when(() => share(any())).thenAnswer(
        (_) async => const Left(LocationPermissionPermanentlyDeniedFailure()),
      );

      await controller.turnOn();

      final notice = controller.state.notice!;
      expect(notice.kind, LocationNoticeKind.failed);
      expect(notice.failure, isA<LocationPermissionPermanentlyDeniedFailure>());
    });

    test('refresh during a live session keeps liveUntil', () async {
      when(() => share(any())).thenAnswer((_) async => Right(_sharedFix));
      final until = DateTime.utc(2026, 12, 20, 14);

      await controller.refresh(liveUntil: until);

      final params = lastShare();
      expect(params.liveUntil, until);
      expect(params.mayAskPermission, isTrue);
    });

    test('the same failure twice gives two notices', () async {
      when(() => share(any()))
          .thenAnswer((_) async => const Left(LocationServicesOffFailure()));

      await controller.turnOn();
      final first = controller.state.notice!.seq;
      await controller.refresh();

      expect(controller.state.notice!.seq, greaterThan(first));
    });

    test('a second action while busy is ignored', () async {
      final pending = Completer<Either<Failure, DeviceFix>>();
      when(() => share(any())).thenAnswer((_) => pending.future);

      final first = controller.turnOn();
      expect(controller.state.busy, isTrue);
      await controller.turnOff();
      pending.complete(Right(_sharedFix));
      await first;

      verifyNever(() => stop(any()));
      expect(controller.state.busy, isFalse);
    });

    test('turning off deletes and never touches the device', () async {
      when(() => stop(any())).thenAnswer((_) async => const Right(null));

      await controller.turnOff();

      final p = verify(() => stop(captureAny())).captured.single
          as StopSharingLocationParams;
      expect(p.baseId, baseId);
      expect(p.uid, uid);
      verifyNever(() => share(any()));
    });
  });

  group('LocationAutoRefresher (D3)', () {
    var now = DateTime.utc(2026, 12, 20, 12);
    late LocationAutoRefresher refresher;

    setUp(() {
      now = DateTime.utc(2026, 12, 20, 12);
      refresher = LocationAutoRefresher(share: share, clock: () => now);
      when(() => share(any())).thenAnswer((_) async => Right(_sharedFix));
    });

    Future<bool> refresh({
      BaseId? base,
      bool isSharing = true,
      bool locationTabVisible = true,
    }) =>
        refresher.maybeRefresh(
          baseId: base ?? baseId,
          uid: uid,
          isSharing: isSharing,
          locationTabVisible: locationTabVisible,
        );

    test('does nothing for someone who isn\'t sharing', () async {
      expect(await refresh(isSharing: false), isFalse);
      verifyNever(() => share(any()));
    });

    test('the first refresh may ask; a later one does not', () async {
      expect(await refresh(), isTrue);
      expect(lastShare().mayAskPermission, isTrue);

      now = now.add(kAutoRefreshThrottle);
      expect(await refresh(), isTrue);
      expect(lastShare().mayAskPermission, isFalse);
    });

    test('off the Location tab does not ask or use up the prompt', () async {
      expect(await refresh(locationTabVisible: false), isTrue);
      expect(lastShare().mayAskPermission, isFalse);

      expect(await refresh(), isTrue);
      expect(lastShare().mayAskPermission, isTrue);
    });

    test('at most once per throttle window, per base', () async {
      expect(kAutoRefreshThrottle, const Duration(minutes: 10));
      expect(await refresh(), isTrue);

      now = now.add(kAutoRefreshThrottle - const Duration(seconds: 1));
      expect(await refresh(), isFalse);
      expect(await refresh(base: otherBase), isTrue);

      now = now.add(const Duration(seconds: 1));
      expect(await refresh(), isTrue);
      verify(() => share(any())).called(3);
    });

    test('a tapped ask refreshes once inside the throttle', () async {
      expect(await refresh(), isTrue);
      now = now.add(const Duration(minutes: 1));
      expect(
        await refresher.maybeRefresh(
          baseId: baseId,
          uid: uid,
          isSharing: true,
          locationTabVisible: true,
          ignoreThrottle: true,
        ),
        isTrue,
      );
      verify(() => share(any())).called(2);
    });

    test('a failed attempt still counts toward the throttle', () async {
      when(() => share(any()))
          .thenAnswer((_) async => const Left(LocationPermissionFailure()));

      expect(await refresh(), isTrue);
      expect(await refresh(), isFalse);
    });

    test('an attempt already in flight blocks another', () async {
      final pending = Completer<Either<Failure, DeviceFix>>();
      when(() => share(any())).thenAnswer((_) => pending.future);

      final first = refresh();
      expect(await refresh(base: otherBase), isFalse);
      pending.complete(Right(_sharedFix));
      expect(await first, isTrue);
    });
  });
}
