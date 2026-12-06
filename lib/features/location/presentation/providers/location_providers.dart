import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:moonbase_skeleton/features/location/domain/repositories/device_location.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/share_my_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/stop_sharing_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/watch_base_locations.dart';

final locationRepositoryProvider = Provider<LocationRepository>((ref) {
  throw UnimplementedError('Provide LocationRepository in app wiring');
});

final deviceLocationProvider = Provider<DeviceLocation>((ref) {
  throw UnimplementedError('Provide DeviceLocation in app wiring');
});

final watchBaseLocationsUseCaseProvider = Provider(
  (ref) => WatchBaseLocations(ref.read(locationRepositoryProvider)),
);

final shareMyLocationUseCaseProvider = Provider(
  (ref) => ShareMyLocation(
    ref.read(locationRepositoryProvider),
    ref.read(deviceLocationProvider),
  ),
);

final stopSharingLocationUseCaseProvider = Provider(
  (ref) => StopSharingLocation(ref.read(locationRepositoryProvider)),
);
