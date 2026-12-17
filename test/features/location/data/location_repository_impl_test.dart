import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/data/datasources/location_data_source.dart';
import 'package:moonbase_skeleton/features/location/data/repositories/location_repository_impl.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_request.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_freshness.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';

class _FakeLocationDataSource implements LocationDataSource {
  final controller = StreamController<LocationBatch>();
  final written = <String, DeviceFix>{};
  final liveUntil = <String, DateTime?>{};
  final cleared = <String>[];
  final deleted = <String>[];
  String? watchedBaseId;

  /// When true, writes never complete, as on a dual-stack hang.
  bool hangWrites = false;

  @override
  Stream<LocationBatch> watchLocations({required String baseId}) {
    watchedBaseId = baseId;
    return controller.stream;
  }

  @override
  Future<void> setLocation({
    required String baseId,
    required String uid,
    required DeviceFix fix,
    DateTime? liveUntil,
  }) {
    if (hangWrites) return Completer<void>().future;
    final key = '$baseId/$uid';
    written[key] = fix;
    this.liveUntil[key] = liveUntil;
    return Future<void>.value();
  }

  @override
  Future<void> clearLiveUntil({required String baseId, required String uid}) {
    if (hangWrites) return Completer<void>().future;
    cleared.add('$baseId/$uid');
    return Future<void>.value();
  }

  @override
  Future<void> deleteLocation({required String baseId, required String uid}) {
    if (hangWrites) return Completer<void>().future;
    deleted.add('$baseId/$uid');
    return Future<void>.value();
  }

  final asks = <String>[];
  final requests = StreamController<List<LocationRequest>>();

  @override
  Future<void> setLocationRequest({
    required String baseId,
    required String uid,
  }) {
    if (hangWrites) return Completer<void>().future;
    asks.add('$baseId/$uid');
    return Future<void>.value();
  }

  @override
  Stream<List<LocationRequest>> watchLocationRequests(
          {required String baseId}) =>
      requests.stream;
}

void main() {
  final baseId = 'base1'.bid;
  final uid = 'bob'.uid;
  final fix = DeviceFix(
    lat: 35.6595,
    lng: 139.7005,
    accuracyM: 12,
    capturedAt: DateTime.utc(2026, 12, 20, 9),
  );
  final bob = MemberLocation(
    uid: uid,
    lat: fix.lat,
    lng: fix.lng,
    accuracyM: fix.accuracyM,
    capturedAt: fix.capturedAt,
  );

  late _FakeLocationDataSource source;
  late LocationRepositoryImpl repo;

  setUp(() {
    source = _FakeLocationDataSource();
    repo = LocationRepositoryImpl(source: source);
  });

  Failure leftOf<T>(Either<Failure, T> e) =>
      e.match((f) => f, (_) => fail('expected Left, got Right'));

  group('watchLocations', () {
    test('batches become feeds with cache-or-live freshness', () async {
      final expectation = expectLater(
        repo.watchLocations(baseId: baseId),
        emitsInOrder([
          LocationFeed(locations: [bob], freshness: LocationFreshness.cached),
          LocationFeed(locations: [bob], freshness: LocationFreshness.live),
        ]),
      );

      source.controller
        ..add(LocationBatch(locations: [bob], fromCache: true))
        ..add(LocationBatch(locations: [bob], fromCache: false));

      await expectation;
      expect(source.watchedBaseId, 'base1');
    });

    test('an identical repeat batch is emitted once', () async {
      final expectation = expectLater(
        repo.watchLocations(baseId: baseId),
        emitsInOrder([
          const LocationFeed(
            locations: [],
            freshness: LocationFreshness.live,
          ),
          LocationFeed(locations: [bob], freshness: LocationFreshness.live),
        ]),
      );

      source.controller
        ..add(const LocationBatch(locations: [], fromCache: false))
        ..add(const LocationBatch(locations: [], fromCache: false))
        ..add(LocationBatch(locations: [bob], fromCache: false));

      await expectation;
    });

    test('stream errors arrive as typed Failures', () async {
      final expectation = expectLater(
        repo.watchLocations(baseId: baseId),
        emitsError(isA<PermissionDeniedFailure>()),
      );

      source.controller.addError(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );

      await expectation;
    });
  });

  group('writes', () {
    test('shareLocation writes the fix under the base and uid', () async {
      final result = await repo.shareLocation(
        baseId: baseId,
        uid: uid,
        fix: fix,
      );

      expect(result.isRight, isTrue);
      expect(source.written, {'base1/bob': fix});
    });

    test('shareLocation stores liveUntil when the share is live', () async {
      final until = DateTime.utc(2026, 12, 20, 11);

      final result = await repo.shareLocation(
        baseId: baseId,
        uid: uid,
        fix: fix,
        liveUntil: until,
      );

      expect(result.isRight, isTrue);
      expect(source.liveUntil['base1/bob'], until);
    });

    test('clearLiveUntil removes the deadline and keeps the doc', () async {
      final result = await repo.clearLiveUntil(baseId: baseId, uid: uid);

      expect(result.isRight, isTrue);
      expect(source.cleared, ['base1/bob']);
      expect(source.deleted, isEmpty);
    });

    test('stopSharing deletes the doc', () async {
      final result = await repo.stopSharing(baseId: baseId, uid: uid);

      expect(result.isRight, isTrue);
      expect(source.deleted, ['base1/bob']);
    });

    test('a write that never completes becomes NetworkTimeoutFailure (A3)', () {
      fakeAsync((async) {
        source.hangWrites = true;
        Either<Failure, void>? shared;
        Either<Failure, void>? stopped;

        repo
            .shareLocation(baseId: baseId, uid: uid, fix: fix)
            .then((r) => shared = r);
        repo.stopSharing(baseId: baseId, uid: uid).then((r) => stopped = r);
        async.elapse(kGuardTimeout + const Duration(seconds: 1));

        expect(leftOf(shared!), isA<NetworkTimeoutFailure>());
        expect(leftOf(stopped!), isA<NetworkTimeoutFailure>());
      });
    });
  });
}
