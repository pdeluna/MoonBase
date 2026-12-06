import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Widget tests turn the globe off: it needs GPU shaders and an image
/// decode that the test environment doesn't provide. The app never does.
final locationGlobeEnabledProvider = Provider<bool>((ref) => true);

/// A row tap asks the globe to fly to that member. [seq] grows with every
/// tap, so tapping the same row twice flies back to them.
final locationGlobeFocusProvider =
    StateProvider.autoDispose<({String id, int seq})?>((ref) => null);
