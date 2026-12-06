import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Country lines, province and state lines, and city names for the globe
/// (D10). Built by `tool/build_globe_overlay.py` from Natural Earth, which
/// is public domain. Credit: docs/location/ASSETS.md.
const String kGlobeOverlayAsset = 'assets/geo/globe_overlay.geojson';

/// A line as `[longitude, latitude]` pairs, in GeoJSON order.
typedef GlobeLine = List<List<double>>;

/// A city whose name shows on the globe.
@immutable
class GlobeCity {
  const GlobeCity({
    required this.name,
    required this.lat,
    required this.lng,
    required this.minZoom,
    required this.labelOnLeft,
  });

  final String name;
  final double lat;
  final double lng;

  /// The globe zoom from which the name shows. The build tool picks it, and
  /// [labelOnLeft], so the name never overlaps a bigger city's.
  final double minZoom;

  /// Whether the name sits left of the dot rather than right of it.
  final bool labelOnLeft;
}

@immutable
class GlobeOverlay {
  const GlobeOverlay({
    required this.countryLines,
    required this.provinceLines,
    required this.cities,
  });

  final List<GlobeLine> countryLines;
  final List<GlobeLine> provinceLines;
  final List<GlobeCity> cities;
}

/// Loads the bundled overlay, parsing it off the UI thread.
Future<GlobeOverlay> loadGlobeOverlay(AssetBundle bundle) async {
  final source = await bundle.loadString(kGlobeOverlayAsset);
  return compute(parseGlobeOverlay, source);
}

/// Parses the overlay asset. Features of a kind this version doesn't know
/// are skipped.
GlobeOverlay parseGlobeOverlay(String source) {
  final collection = jsonDecode(source) as Map<String, dynamic>;
  final countryLines = <GlobeLine>[];
  final provinceLines = <GlobeLine>[];
  final cities = <GlobeCity>[];

  for (final raw in collection['features'] as List<dynamic>) {
    final feature = raw as Map<String, dynamic>;
    final properties = feature['properties'] as Map<String, dynamic>;
    final geometry = feature['geometry'] as Map<String, dynamic>;
    switch (properties['kind']) {
      case 'country_lines':
        countryLines.addAll(_linesOf(geometry));
      case 'province_lines':
        provinceLines.addAll(_linesOf(geometry));
      case 'city':
        final at = geometry['coordinates'] as List<dynamic>;
        cities.add(
          GlobeCity(
            name: properties['name'] as String,
            lng: (at[0] as num).toDouble(),
            lat: (at[1] as num).toDouble(),
            minZoom: (properties['min_zoom'] as num).toDouble(),
            labelOnLeft: properties['side'] == 'left',
          ),
        );
    }
  }

  return GlobeOverlay(
    countryLines: List.unmodifiable(countryLines),
    provinceLines: List.unmodifiable(provinceLines),
    cities: List.unmodifiable(cities),
  );
}

List<GlobeLine> _linesOf(Map<String, dynamic> multiLineString) => [
      for (final line in multiLineString['coordinates'] as List<dynamic>)
        [
          for (final point in line as List<dynamic>)
            [
              ((point as List<dynamic>)[0] as num).toDouble(),
              (point[1] as num).toDouble(),
            ],
        ],
    ];
