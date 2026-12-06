import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:moonbase_skeleton/features/location/presentation/globe/globe_overlay.dart';

/// Widget tests turn the globe off: it needs GPU shaders and an image
/// decode that the test environment doesn't provide. The app never does.
final locationGlobeEnabledProvider = Provider<bool>((ref) => true);

/// The member last picked: a row tap, a globe pin tap or a street-map marker
/// tap. The globe and the street map both follow it. [seq] grows with every
/// pick, so picking the same member again moves back to them.
final locationGlobeFocusProvider =
    StateProvider.autoDispose<({String id, int seq})?>((ref) => null);

/// Lines and city names for the globe, loaded once per session, the first
/// time the globe shows. Until then (or if it fails) the globe shows without
/// them.
final globeOverlayProvider =
    FutureProvider<GlobeOverlay>((ref) => loadGlobeOverlay(rootBundle));
