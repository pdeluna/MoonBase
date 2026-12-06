import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:moonbase_skeleton/features/location/data/places/place_index.dart';
import 'package:moonbase_skeleton/features/location/data/places/places_asset.dart';

/// Loaded once per session, the first time the Location tab needs it.
/// Until then, rows simply show no place.
final placeIndexProvider =
    FutureProvider<PlaceIndex>((ref) => loadPlaceIndex(rootBundle));
