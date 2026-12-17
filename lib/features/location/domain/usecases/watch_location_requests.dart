import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_request.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';

class WatchLocationRequests {
  const WatchLocationRequests(this.repo);

  final LocationRepository repo;

  Stream<List<LocationRequest>> call({required BaseId baseId}) =>
      repo.watchLocationRequests(baseId: baseId);
}
