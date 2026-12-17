import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/failures/location_failures.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_request.dart';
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
  final fixes = <DeviceFix>[];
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
    fixes.add(fix);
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

  @override
  Future<Either<Failure, void>> askForUpdate({
    required BaseId baseId,
    required UserId uid,
  }) async =>
      const Right(null);

  @override
  Stream<List<LocationRequest>> watchLocationRequests(
          {required BaseId baseId}) =>
      const Stream.empty();
}

class _Device implements DeviceLocation {
  _Device(this.fix);

  final DeviceFix fix;
  DeviceFix? next;
  final points = StreamController<DeviceFix>.broadcast();
  var asks = 0;
  bool? lastAsk;

  @override
  Future<Either<Failure, DeviceFix>> currentFix({
    required bool mayAskPermission,
  }) async {
    asks++;
    lastAsk = mayAskPermission;
    final chosen = next ?? fix;
    next = null;
    return Right(chosen);
  }

  Duration? interval;

  @override
  Stream<DeviceFix> watchFixes({Duration? interval}) {
    this.interval = interval;
    return points.stream;
  }
}

class _Service implements LiveLocationForegroundService {
  final starts = <({String title, String body})>[];
  final stopped = <({String title, String body})>[];
  var stops = 0;
  void Function()? onStop;
  void Function()? onStartFailed;
  void Function()? onNotificationsBlocked;

  @override
  Future<void> start({required String title, required String body}) async {
    starts.add((title: title, body: body));
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> showStopped({
    required String title,
    required String body,
  }) async {
    stopped.add((title: title, body: body));
  }

  @override
  void listenForStop(
    void Function() onStop, {
    void Function()? onStartFailed,
    void Function()? onNotificationsBlocked,
  }) {
    this.onStop = onStop;
    this.onStartFailed = onStartFailed;
    this.onNotificationsBlocked = onNotificationsBlocked;
  }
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
  late _Alarm flush;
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
        flushAlarm: flush,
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
    flush = _Alarm();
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

  DeviceFix at(double lat) => DeviceFix(
        lat: lat,
        lng: fix.lng,
        accuracyM: fix.accuracyM,
        capturedAt: now,
      );

  test('the first write is immediate and the next waits ten minutes', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    final until = now.add(kLiveShareMax);
    expect(repo.shares, [until]);
    expect(controller.state.liveUntil, until);
    expect(alarm.delay, kLiveShareMax);
    expect(service.starts.single.title, liveNotificationTitle('Family'));
    expect(
      service.starts.single.body,
      liveNotificationBody(debugShort: false),
    );

    device.points.add(fix);
    await settle();
    expect(repo.shares, [until]);

    now = now.add(const Duration(minutes: 9, seconds: 59));
    device.points.add(fix);
    await settle();
    expect(repo.shares, [until]);

    now = now.add(const Duration(seconds: 1));
    device.points.add(fix);
    await settle();
    expect(repo.shares, [until, until]);
  });

  test('a move is written when the gap elapses, with no further fix', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    now = now.add(const Duration(minutes: 1));
    device.points.add(at(fix.lat + 0.003));
    await settle();
    expect(repo.shares, hasLength(1));

    now = now.add(const Duration(minutes: 1));
    device.points.add(at(fix.lat + 0.006));
    await settle();

    expect(repo.shares, hasLength(1));
    final extended = now.add(kLiveShareMax);
    expect(controller.state.liveUntil, extended);
    expect(flush.delay, const Duration(minutes: 8));

    now = now.add(flush.delay!);
    flush.fire!.call();
    await settle();

    expect(repo.shares, hasLength(2));
    expect(repo.shares.last, extended);
    expect(service.stopped, isEmpty);
  });

  test('a move near the stored deadline writes immediately', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();
    final stored = controller.state.liveUntil!;

    now = now.add(const Duration(minutes: 110));
    device.points.add(fix);
    await settle();
    expect(repo.shares, [stored, stored]);

    now = now.add(const Duration(minutes: 1));
    device.points.add(at(fix.lat + 0.003));
    await settle();

    expect(repo.shares, hasLength(3));
    expect(repo.shares.last, now.add(kLiveShareMax));
  });

  test('an immediate move drops the queued heartbeat', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();
    final stored = controller.state.liveUntil!;

    now = now.add(const Duration(minutes: 110));
    device.points.add(fix);
    await settle();
    expect(repo.shares, [stored, stored]);

    now = now.add(const Duration(minutes: 1));
    device.points.add(fix);
    await settle();
    expect(repo.shares, [stored, stored]);
    expect(flush.fire, isNotNull);

    now = now.add(const Duration(minutes: 1));
    final moved = at(fix.lat + 0.003);
    device.points.add(moved);
    await settle();

    final deadline = now.add(kLiveShareMax);
    expect(repo.shares, hasLength(3));
    expect(repo.fixes.last.lat, moved.lat);
    expect(repo.shares.last, deadline);
    expect(flush.fire, isNull);

    now = now.add(kLiveShareWriteGap);
    flush.fire?.call();
    await settle();

    expect(repo.shares, hasLength(3));
    expect(repo.fixes.last.lat, moved.lat);
    expect(repo.shares.last, deadline);
  });

  test('a coarse fix writes nothing, including when a write is due', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();
    final until = controller.state.liveUntil!;

    now = now.add(const Duration(minutes: 5));
    device.points.add(
      DeviceFix(
        lat: fix.lat + 0.009,
        lng: fix.lng,
        accuracyM: 1000,
        capturedAt: now,
      ),
    );
    await settle();

    expect(controller.state.liveUntil, until);
    expect(repo.shares, [until]);
    expect(repo.fixes.last.lat, fix.lat);

    now = now.add(kLiveShareWriteGap);
    device.points.add(
      DeviceFix(
        lat: fix.lat + 0.009,
        lng: fix.lng,
        accuracyM: 1000,
        capturedAt: now,
      ),
    );
    await settle();

    expect(controller.state.liveUntil, until);
    expect(repo.shares, [until]);
    expect(repo.fixes, hasLength(1));
    expect(repo.fixes.single.lat, fix.lat);
    expect(repo.fixes.single.capturedAt, fix.capturedAt);
  });

  test(
      'an ask writes one fresh fix immediately, and a coarse one writes nothing',
      () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();
    final until = controller.state.liveUntil!;
    final asksBefore = device.asks;
    now = now.add(const Duration(minutes: 5));
    final fresh = DeviceFix(
      lat: fix.lat,
      lng: fix.lng,
      accuracyM: 20,
      capturedAt: now,
    );
    device.next = fresh;
    final requestedAt = now;

    await controller.answerRequest(
      requesterUid: 'mom'.uid,
      requestedAt: requestedAt,
    );
    await settle();

    expect(device.lastAsk, isFalse);
    expect(device.asks, asksBefore + 1);
    expect(repo.shares, [until, until]);
    expect(repo.fixes.last.capturedAt, now);
    expect(controller.state.liveUntil, until);

    await controller.answerRequest(
      requesterUid: 'mom'.uid,
      requestedAt: requestedAt,
    );
    await settle();
    expect(repo.shares, [until, until]);

    device.next = DeviceFix(
      lat: fix.lat + 0.009,
      lng: fix.lng,
      accuracyM: 1000,
      capturedAt: now,
    );
    await controller.answerRequest(
      requesterUid: 'dad'.uid,
      requestedAt: requestedAt.add(const Duration(seconds: 1)),
    );
    await settle();
    expect(repo.shares, [until, until]);
    expect(repo.fixes.last.capturedAt, now);
    expect(controller.state.liveUntil, until);
  });

  test('a 50 m-accuracy fix 300 m away extends Live', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    now = now.add(const Duration(minutes: 5));
    device.points.add(
      DeviceFix(
        lat: fix.lat + 0.0027,
        lng: fix.lng,
        accuracyM: 50,
        capturedAt: now,
      ),
    );
    await settle();

    expect(controller.state.liveUntil, now.add(kLiveShareMax));
  });

  test('jitter inside 250 m does not extend liveUntil', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();
    final until = controller.state.liveUntil!;

    device.points.add(at(fix.lat + 0.001));
    await settle();

    expect(controller.state.liveUntil, until);
    expect(repo.shares, [until]);
  });

  test('two hours still stops live sharing and posts the notice', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    now = controller.state.liveUntil!;
    alarm.fire!.call();
    await settle();

    expect(service.stopped.single.title, liveStoppedTitle);
    expect(service.stopped.single.body, 'No movement for 2 hours');
    expect(repo.clears, [1]);
    expect(controller.state.liveUntil, isNull);
  });

  test('the 12 hour cap stops live sharing', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    now = now.add(kLiveShareHardCap);
    device.points.add(at(fix.lat + 0.003));
    await settle();

    expect(service.stopped.single.body, '12-hour limit reached');
    expect(repo.clears, [1]);
    expect(controller.state.isOnFor(baseId), isFalse);
  });

  test('short timings apply only while the developer toggle is on', () async {
    controller.dispose();
    debugShort = true;
    controller = build();

    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    expect(controller.state.liveUntil, now.add(kLiveShareDebugDuration));
    expect(alarm.delay, kLiveShareDebugDuration);
    expect(device.interval, kLiveShareDebugWriteGap);

    now = now.add(const Duration(seconds: 20));
    device.points.add(at(fix.lat + 0.003));
    await settle();
    expect(repo.shares, hasLength(1));
    expect(flush.delay, const Duration(seconds: 40));

    now = now.add(kLiveShareDebugCap);
    device.points.add(at(fix.lat + 0.006));
    await settle();
    expect(service.stopped.single.body, '10-minute limit reached');
    expect(controller.state.liveUntil, isNull);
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
    expect(service.stopped, isEmpty);
  });

  test('a foreground start failure turns live off and shows it', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    service.onStartFailed!.call();
    await settle();

    expect(controller.state.isOnFor(baseId), isFalse);
    expect(
      controller.state.notice!.failure,
      isA<LiveLocationStartFailure>(),
    );
    expect(repo.clears, [1]);
    expect(service.stopped, isEmpty);
  });

  test('notifications off keeps live on and shows a notice', () async {
    await controller.turnOn(baseId: baseId, uid: uid, baseName: 'Family');
    await settle();

    service.onNotificationsBlocked!.call();
    await settle();

    expect(controller.state.isOnFor(baseId), isTrue);
    expect(
      controller.state.notice!.failure,
      isA<LiveLocationNotificationsFailure>(),
    );
    expect(repo.clears, isEmpty);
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
    expect(service.starts, hasLength(1));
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
    expect(service.starts, isEmpty);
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
    expect(service.starts, isEmpty);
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
    expect(service.starts, hasLength(1));

    controller.reconcile(
      baseId: baseId,
      uid: uid,
      baseName: 'Family',
      mine: mine(until),
    );
    await settle();

    expect(repo.clears, [1, 1]);
    expect(repo.shares, hasLength(1));
    expect(service.starts, hasLength(1));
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
