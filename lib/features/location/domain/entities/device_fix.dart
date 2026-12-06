import 'package:flutter/foundation.dart';

/// One reading from this phone's location services.
@immutable
class DeviceFix {
  const DeviceFix({
    required this.lat,
    required this.lng,
    required this.accuracyM,
    required this.capturedAt,
  });

  final double lat;
  final double lng;

  /// Radius of uncertainty in metres, as the OS reports it.
  final double accuracyM;

  /// When the phone took the reading, in UTC. Readers see this as "x ago",
  /// never the server's write time: a write can wait offline.
  final DateTime capturedAt;

  @override
  bool operator ==(Object other) =>
      other is DeviceFix &&
      other.lat == lat &&
      other.lng == lng &&
      other.accuracyM == accuracyM &&
      other.capturedAt == capturedAt;

  @override
  int get hashCode => Object.hash(lat, lng, accuracyM, capturedAt);
}
