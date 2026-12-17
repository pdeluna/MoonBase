import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_request.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';

/// One snapshot of a base's location docs, already decoded.
class LocationBatch {
  const LocationBatch({required this.locations, required this.fromCache});

  final List<MemberLocation> locations;

  /// `snapshot.metadata.isFromCache` alone (R5), as calendar and chat.
  final bool fromCache;
}

/// Data-layer seam under [LocationRepositoryImpl], with plain string ids.
abstract class LocationDataSource {
  Stream<LocationBatch> watchLocations({required String baseId});

  /// Completes when the server acknowledges the write. The repository bounds
  /// the wait; the write stays queued on the phone either way.
  Future<void> setLocation({
    required String baseId,
    required String uid,
    required DeviceFix fix,
    DateTime? liveUntil,
  });

  /// Removes `liveUntil` and refreshes `updatedAt`. The location doc stays,
  /// so sharing stays on. Completes when the server acknowledges the update.
  Future<void> clearLiveUntil({required String baseId, required String uid});

  Future<void> deleteLocation({required String baseId, required String uid});

  /// Completes when the server acknowledges the ask. The repository bounds
  /// the wait.
  Future<void> setLocationRequest({
    required String baseId,
    required String uid,
  });

  Stream<List<LocationRequest>> watchLocationRequests({required String baseId});
}
