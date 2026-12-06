import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the top of the Location tab shows.
enum LocationView { globe, street }

/// Starts on the globe each time the tab opens.
final locationViewProvider =
    StateProvider.autoDispose<LocationView>((ref) => LocationView.globe);

/// Widget tests turn the street map off: it's a native platform view that
/// `flutter test` can't render. The app never does.
final locationStreetMapEnabledProvider = Provider<bool>((ref) => true);
