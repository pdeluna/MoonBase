import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/domain/live_alarm.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/device_location.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/live_location_foreground_service.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/clear_live_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/publish_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/share_my_location.dart';
import 'package:moonbase_skeleton/features/location/presentation/controllers/live_location_controller.dart';
import 'package:moonbase_skeleton/features/location/presentation/live_location_copy.dart';

class _Repo implements LocationRepository {
  final shares = <DateTime?>[];
  final clears = <int>[];
  Failure? nextClearFailure;
  Failure? shareFailure;
  Completer<void>? shareGate;

  @override
  Stream<LocationFeed> watchLocations({required BaseId baseId}) =>
      const Stream.empty();

  @override
  Future<Either<Failure, void>> shareLocation({
    required BaseId baseId,
    required UserId uid,
    required DeviceFix fix,
    DateTime? liveUntil,
  }) async {
    shares.add(liveUntil);
    final gate = shareGate;
    if (gate != null) await gate.future;
    final failure = shareFailure;
    shareFailure = null;
    if (failure != null) return Left(failure);
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> clearLiveUntil({
    required BaseId baseId,
    required UserId uid,
  }) async {
    clears.add(1);
    final failure = nextClearFailure;
    nextClearFailure = null;
    if (failure != null) return Left(failure);
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> stopSharing({
    required BaseId baseId,
    required UserId uid,
  }) async =>
      const Right(null);
}

class _Device implements DeviceLocation {
  _Device(this.fix);

  final DeviceFix fix;
  final points = StreamController<DeviceFix>.broadcast();
  var asks = 0;
  bool? lastAsk;

  @override
  Future<Either<Failure, DeviceFix>> currentFix({
    required bool mayAskPermission,
  }) async {
    asks++;
    lastAsk = mayAskPermission;
    return Right(fix);
  }

  @override
  Stream<DeviceFix> watchFixes() => points.stream;
}

class _Service implements LiveLocationForegroundService {
  final texts = <String>[];
  var stops = 0;
  void Function()? onStop;

  @override
  Future<void> start({required String text}) async => texts.add(text);

  @override
  Future<void> stop() async => stops++;

  @override
  void listenForStop(void Function() onStop) => this.onStop = onStop;
}

class _Alarm implements LiveAlarm {
  Duration? delay;
  void Function()? fire;
  var cancels = 0;

  @override
  void schedule(Duration delay, void Function() fire) {
    this.delay = delay;
    this.fire = fire;
  }

  @override
  void cancel() {
    cancels++;
    fire = null;
  }
}

void main() {
  final baseId = 'base1'.bid;
  final uid = 'me'.uid;
  final fix = DeviceFix(
    lat: 35.6,
    lng: 139.7,
    accuracyM: 20,
    capturedAt: DateTime.utc(2026, 12, 20, 12),
  );

  late DateTime now;
  late _Repo repo;
  late _Device device;
  late _Service service;
  late _Alarm alarm;
  late LiveLocationController controller;

  var debugShort = false;

  LiveLocationController build() => LiveLocationController(
        share: ShareMyLocation(repo, device),
        publish: PublishLocation(repo),
        clear: ClearLiveLocation(repo),
        device: device,
        service: service,
        now: () => now,
        debugShort: () => debugShort,
        alarm: alarm,
      );

  Future<void> settle() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }

  setUp(() {
    now = DateTime.utc(2026, 12, 20, 12);
    repo = _Repo();
    device = _Device(fix);
    service = _Service();
    alarm = _Alarm();
    debugShort = false;
    controller = build();
  });

  tearDown(() {
    controller.dispose();
    device.points.close();
  });

  MemberLocation mine(DateTime? until) => MemberLocation(
        uid: uid,
        lat: fix.lat,
        lng: fix.lng,
        accuracyM: fix.accuracyM,
        capturedAt: fix.capturedAt,
        liveUntil: until,
      );

  test('the first write is immediate and the next waits five minutes',
      () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    final until = now.add(kLiveShareMax);
    expect(repo.shares, [until]);
    expect(controller.state.liveUntil, until);
    expect(alarm.delay, kLiveShareMax);
    expect(
      service.texts.single,
      liveNotificationText(baseName: 'Family', liveUntil: until),
    );

    device.points.add(fix);
    await settle();
    expect(repo.shares, [until]);

    now = now.add(const Duration(minutes: 4, seconds: 59));
    device.points.add(fix);
    await settle();
    expect(repo.shares, [until]);

    now = now.add(const Duration(seconds: 1));
    device.points.add(fix);
    await settle();
    expect(repo.shares, [until, until]);
  });

  test('a debug deadline is three minutes and the alarm clears it', () async {
    controller.dispose();
    debugShort = true;
    controller = build();

    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    expect(controller.state.liveUntil, now.add(kLiveShareDebugDuration));
    expect(alarm.delay, kLiveShareDebugDuration);

    final fire = alarm.fire!;
    fire();
    await settle();

    expect(repo.clears, [1]);
    expect(controller.state.liveUntil, isNull);
    expect(service.stops, greaterThan(0));
  });

  test('toggling short timings does not change a running session', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    final until = now.add(kLiveShareMax);
    expect(controller.state.liveUntil, until);

    debugShort = true;
    device.points.add(fix);
    await settle();
    expect(controller.state.liveUntil, until);
    expect(alarm.delay, kLiveShareMax);

    await controller.turnOff();
    await settle();
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    expect(controller.state.liveUntil, now.add(kLiveShareDebugDuration));
  });

  test('the notification Stop clears liveUntil', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    service.onStop!.call();
    await settle();

    expect(repo.clears, [1]);
    expect(controller.state.isOnFor(baseId), isFalse);
  });

  test('a stale feed does not restart a share that just stopped', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();
    final until = controller.state.liveUntil!;
    await controller.turnOff();
    await settle();
    final shares = repo.shares.length;

    controller.reconcile(
      baseId: baseId,
      uid: uid,
      baseName: 'Family',
      mine: mine(until),
    );
    await settle();

    expect(repo.shares, hasLength(shares));
    expect(controller.state.liveUntil, isNull);
  });

  test('a feed echo during turnOn does not clear the session', () async {
    final gate = Completer<void>();
    repo.shareGate = gate;
    final pending =
        controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();
    final until = now.add(kLiveShareMax);

    controller.reconcile(
      baseId: baseId,
      uid: uid,
      baseName: 'Family',
      mine: mine(until),
    );
    await settle();

    expect(repo.shares, [until]);
    expect(repo.clears, isEmpty);
    expect(controller.state.isOnFor(baseId), isFalse);
    gate.complete();
    await pending;
    await settle();

    expect(controller.state.isOnFor(baseId), isTrue);
    expect(controller.state.liveUntil, until);
    expect(repo.clears, isEmpty);
    expect(service.texts, hasLength(1));
  });

  test('a failed turnOn shows the failure and still clears a leftover',
      () async {
    repo.shareFailure = const UnknownFailure('unavailable');

    final result =
        await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    expect(result.isLeft, isTrue);
    expect(controller.state.notice?.failure, isA<UnknownFailure>());
    expect(controller.state.isOnFor(baseId), isFalse);
    final until = now.add(const Duration(minutes: 40));
    controller.reconcile(
      baseId: baseId,
      uid: uid,
      baseName: 'Family',
      mine: mine(until),
    );
    await settle();

    expect(repo.clears, [1]);
    expect(service.texts, isEmpty);
  });

  test('opening the app clears a leftover liveUntil and does not start',
      () async {
    final until = now.add(const Duration(minutes: 40));

    controller.reconcile(
      baseId: baseId,
      uid: uid,
      baseName: 'Family',
      mine: mine(until),
    );
    await settle();
    controller.reconcile(
      baseId: baseId,
      uid: uid,
      baseName: 'Family',
      mine: mine(until),
    );
    await settle();

    expect(repo.clears, [1]);
    expect(repo.shares, isEmpty);
    expect(service.texts, isEmpty);
    expect(controller.state.liveUntil, isNull);
    expect(controller.state.isOnFor(baseId), isFalse);
  });

  test('a rejected sign-out clear is retried when the user signs in', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();
    final until = controller.state.liveUntil!;
    repo.nextClearFailure = const UnknownFailure('permission-denied');

    await controller.stopForSignOut();
    await settle();
    expect(controller.state.liveUntil, isNull);
    expect(service.texts, hasLength(1));

    controller.reconcile(
      baseId: baseId,
      uid: uid,
      baseName: 'Family',
      mine: mine(until),
    );
    await settle();

    expect(repo.clears, [1, 1]);
    expect(repo.shares, hasLength(1));
    expect(service.texts, hasLength(1));
    expect(controller.state.liveUntil, isNull);
    expect(controller.state.isOnFor(baseId), isFalse);
  });

  test('an expired doc is cleared once', () async {
    controller.reconcile(
      baseId: baseId,
      uid: uid,
      baseName: 'Family',
      mine: mine(now),
    );
    await settle();
    controller.reconcile(
      baseId: baseId,
      uid: uid,
      baseName: 'Family',
      mine: mine(now),
    );
    await settle();

    expect(repo.clears, [1]);
    expect(repo.shares, isEmpty);
  });

  test('halt does not write; leave deletes the doc itself', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    controller.halt(baseId);
    await settle();

    expect(repo.clears, isEmpty);
    expect(controller.state.liveUntil, isNull);
  });

  test('sign-out clears liveUntil', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    await controller.stopForSignOut();
    await settle();

    expect(repo.clears, [1]);
  });
}
