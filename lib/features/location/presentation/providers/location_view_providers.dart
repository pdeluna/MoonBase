import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the top of the Location tab shows.
enum LocationView { globe, street }

/// Starts on the globe each time the tab opens.
final locationViewProvider =
    StateProvider.autoDispose<LocationView>((ref) => LocationView.globe);

/// A chat pin for the street map. Not autoDispose: chat sets it, then the
/// Location tab reads it. The tab clears it when it closes.
@immutable
class SharedMapPoint {
  const SharedMapPoint({
    required this.lat,
    required this.lng,
    required this.label,
  });

  final double lat;
  final double lng;
  final String label;
}

final sharedMapPointProvider = StateProvider<SharedMapPoint?>((ref) => null);

/// True while a "send my location to chat" fix or post is in flight.
final locationPingBusyProvider = StateProvider<bool>((ref) => false);

/// Widget tests turn the street map off: it's a native platform view that
/// `flutter test` can't render. The app never does.
final locationStreetMapEnabledProvider = Provider<bool>((ref) => true);
