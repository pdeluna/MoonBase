import 'dart:math' as math;

/// A named populated place from GeoNames.
class Place {
  const Place(this.lat, this.lng, this.name);

  final double lat;
  final double lng;
  final String name;
}

/// Nearest-place lookup that runs entirely on the phone.
///
/// Places are bucketed into 1° × 1° cells. A lookup checks the point's cell
/// and its neighbours, wrapping across the antimeridian. Nothing leaves the
/// device: this replaces a geocoding service, which would see every
/// member's coordinates.
class PlaceIndex {
  PlaceIndex._(this._cells);

  factory PlaceIndex.fromPlaces(Iterable<Place> places) {
    final cells = <int, List<Place>>{};
    for (final p in places) {
      (cells[_cellKey(_latCell(p.lat), _lngCell(p.lng))] ??= <Place>[]).add(p);
    }
    return PlaceIndex._(cells);
  }

  final Map<int, List<Place>> _cells;

  bool get isEmpty => _cells.isEmpty;

  /// The name of the nearest place within [maxKm], or null.
  String? nearest(double lat, double lng, {double maxKm = 50}) {
    final latCell = _latCell(lat);
    final lngCell = _lngCell(lng);
    Place? best;
    var bestKm = double.infinity;
    for (var dLat = -1; dLat <= 1; dLat++) {
      for (var dLng = -1; dLng <= 1; dLng++) {
        final cell = _cells[_cellKey(latCell + dLat, _wrapLng(lngCell + dLng))];
        if (cell == null) continue;
        for (final p in cell) {
          final km = distanceKm(lat, lng, p.lat, p.lng);
          if (km < bestKm) {
            bestKm = km;
            best = p;
          }
        }
      }
    }
    return bestKm <= maxKm ? best?.name : null;
  }

  static int _latCell(double lat) => lat.floor().clamp(-90, 89);
  static int _lngCell(double lng) => _wrapLng(lng.floor());
  static int _wrapLng(int cell) => ((cell + 180) % 360) - 180;
  static int _cellKey(int latCell, int lngCell) =>
      (latCell + 90) * 360 + (lngCell + 180);
}

/// Great-circle distance in kilometres.
double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  double rad(double degrees) => degrees * math.pi / 180;
  final sinHalfLat = math.sin(rad(lat2 - lat1) / 2);
  final sinHalfLng = math.sin(rad(lng2 - lng1) / 2);
  final h = sinHalfLat * sinHalfLat +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * sinHalfLng * sinHalfLng;
  return 2 * 6371.0 * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
}

/// Parses `lat<TAB>lng<TAB>name` lines, as written by
/// `tool/build_places.dart`. Malformed lines are skipped.
List<Place> parsePlacesTsv(String tsv) {
  final places = <Place>[];
  for (final line in tsv.split('\n')) {
    final parts = line.split('\t');
    if (parts.length != 3) continue;
    final lat = double.tryParse(parts[0]);
    final lng = double.tryParse(parts[1]);
    final name = parts[2].trim();
    if (lat == null || lng == null || name.isEmpty) continue;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) continue;
    places.add(Place(lat, lng, name));
  }
  return places;
}
