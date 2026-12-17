import 'dart:async';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/data/datasources/location_data_source.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_freshness.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_request.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';

/// - `watchLocations`: batches become [LocationFeed]s; repeats (metadata-only
///   snapshots) are dropped; stream errors arrive as typed [Failure]s.
/// - writes: `guardWithTimeout`, like chat edit and delete (A3). A
///   [NetworkTimeoutFailure] means "queued on this phone", not "lost".
class LocationRepositoryImpl implements LocationRepository {
  LocationRepositoryImpl({required this.source});

  final LocationDataSource source;

  @override
  Stream<LocationFeed> watchLocations({required BaseId baseId}) => source
      .watchLocations(baseId: baseId.value)
      .map(
        (batch) => LocationFeed(
          locations: List<MemberLocation>.unmodifiable(batch.locations),
          freshness: batch.fromCache
              ? LocationFreshness.cached
              : LocationFreshness.live,
        ),
      )
      .distinct()
      .transform(
        StreamTransformer<LocationFeed, LocationFeed>.fromHandlers(
          handleError: (error, stackTrace, sink) =>
              sink.addError(mapException(error), stackTrace),
        ),
      );

  @override
  Future<Either<Failure, void>> shareLocation({
    required BaseId baseId,
    required UserId uid,
    required DeviceFix fix,
    DateTime? liveUntil,
  }) =>
      guardWithTimeout(
        () => source.setLocation(
          baseId: baseId.value,
          uid: uid.value,
          fix: fix,
          liveUntil: liveUntil,
        ),
      );

  @override
  Future<Either<Failure, void>> clearLiveUntil({
    required BaseId baseId,
    required UserId uid,
  }) =>
      guardWithTimeout(
        () => source.clearLiveUntil(baseId: baseId.value, uid: uid.value),
      );

  @override
  Future<Either<Failure, void>> stopSharing({
    required BaseId baseId,
    required UserId uid,
  }) =>
      guardWithTimeout(
        () => source.deleteLocation(baseId: baseId.value, uid: uid.value),
      );

  @override
  Future<Either<Failure, void>> askForUpdate({
    required BaseId baseId,
    required UserId uid,
  }) =>
      guardWithTimeout(
        () => source.setLocationRequest(baseId: baseId.value, uid: uid.value),
      );

  @override
  Stream<List<LocationRequest>> watchLocationRequests({
    required BaseId baseId,
  }) =>
      source.watchLocationRequests(baseId: baseId.value).transform(
            StreamTransformer<List<LocationRequest>,
                List<LocationRequest>>.fromHandlers(
              handleError: (error, stackTrace, sink) =>
                  sink.addError(mapException(error), stackTrace),
            ),
          );
}
