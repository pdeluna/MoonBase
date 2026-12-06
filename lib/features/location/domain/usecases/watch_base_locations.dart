import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';

class WatchBaseLocations {
  const WatchBaseLocations(this.repo);

  final LocationRepository repo;

  Stream<LocationFeed> call({required BaseId baseId}) =>
      repo.watchLocations(baseId: baseId);
}
