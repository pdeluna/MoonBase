import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_request.dart';

/// Port for `bases/{baseId}/locations/{uid}`.
abstract class LocationRepository {
  /// Every location doc in [baseId], with cache-or-live freshness.
  Stream<LocationFeed> watchLocations({required BaseId baseId});

  /// Writes [fix] as [uid]'s location in [baseId]; creating the doc turns
  /// sharing on. Bounded (A3): a [NetworkTimeoutFailure] means the write is
  /// queued on this phone and will sync, not that it was lost.
  /// [liveUntil] is set only while this share is live. Omitting it leaves
  /// the field off the doc, which ends live sharing on a full replace.
  Future<Either<Failure, void>> shareLocation({
    required BaseId baseId,
    required UserId uid,
    required DeviceFix fix,
    DateTime? liveUntil,
  });

  /// Removes `liveUntil` from [uid]'s doc. Sharing stays on. Bounded and
  /// queued the same way as [shareLocation].
  Future<Either<Failure, void>> clearLiveUntil({
    required BaseId baseId,
    required UserId uid,
  });

  /// Deletes [uid]'s doc in [baseId], which turns sharing off. Bounded and
  /// queued the same way as [shareLocation].
  Future<Either<Failure, void>> stopSharing({
    required BaseId baseId,
    required UserId uid,
  });

  /// Writes `locationRequests/{uid}` with the server time. The rules reject
  /// another write for five minutes.
  Future<Either<Failure, void>> askForUpdate({
    required BaseId baseId,
    required UserId uid,
  });

  /// Every location-request doc in [baseId]. A doc whose time has not
  /// reached the server yet is left out.
  Stream<List<LocationRequest>> watchLocationRequests({required BaseId baseId});
}
