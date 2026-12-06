import 'package:flutter/foundation.dart';
import 'package:flutter_earth_globe/flutter_earth_globe_controller.dart';
import 'package:flutter_earth_globe/point.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_rows.dart';

/// What a globe pin shows. Deliberately leaves out the "x ago" label, so
/// the 30-second label tick doesn't re-create every pin.
@immutable
class GlobePin {
  const GlobePin({
    required this.id,
    required this.lat,
    required this.lng,
    required this.label,
    required this.isMe,
    required this.isStale,
  });

  /// The member's uid.
  final String id;
  final double lat;
  final double lng;
  final String label;
  final bool isMe;
  final bool isStale;

  @override
  bool operator ==(Object other) =>
      other is GlobePin &&
      other.id == id &&
      other.lat == lat &&
      other.lng == lng &&
      other.label == label &&
      other.isMe == isMe &&
      other.isStale == isStale;

  @override
  int get hashCode => Object.hash(id, lat, lng, label, isMe, isStale);
}

/// Same order as the rows: you first, then newest first. So the first pin
/// is also the one the globe faces when it opens.
List<GlobePin> globePinsFor(List<LocationRow> rows) =>
    List<GlobePin>.unmodifiable([
      for (final row in rows)
        GlobePin(
          id: row.uid.value,
          lat: row.lat,
          lng: row.lng,
          label: row.name,
          isMe: row.isMe,
          isStale: row.isStale,
        ),
    ]);

/// Makes [controller]'s points match [to], given that they currently match
/// [from]. Only pins that changed are removed and re-added; a moved pin is
/// one that changed.
void syncGlobePins({
  required FlutterEarthGlobeController controller,
  required List<GlobePin> from,
  required List<GlobePin> to,
  required Point Function(GlobePin pin) pointFor,
}) {
  final keep = to.toSet();
  for (final pin in from) {
    if (!keep.contains(pin)) controller.removePoint(pin.id);
  }
  final had = from.toSet();
  for (final pin in to) {
    if (!had.contains(pin)) controller.addPoint(pointFor(pin));
  }
}
