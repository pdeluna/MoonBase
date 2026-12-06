import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_earth_globe/globe_coordinates.dart';
import 'package:flutter_earth_globe/region.dart';

import 'package:moonbase_skeleton/features/location/presentation/globe/globe_flight.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_overlay.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_pins.dart';

/// Region ids for the two sets of lines. The package upper-cases ids.
const String kCountryLinesId = 'COUNTRY_LINES';
const String kProvinceLinesId = 'PROVINCE_LINES';

const Color kCountryLineColor = Color(0x99FFFFFF);
const double kCountryLineWidth = 0.8;
const Color kProvinceLineColor = Color(0x55FFFFFF);
const double kProvinceLineWidth = 0.5;

/// Province and state lines show from this zoom. Across the whole Earth
/// they'd be clutter.
const double kProvinceLinesFromZoom = 1.0;

/// A city's dot is left out when a sharer's pin stands within this many
/// logical pixels of it: the pin's tip marks the spot. The name still shows.
const double kCityClearOfPinDp = 12;

/// Lines drawn as a globe "region".
///
/// The package only draws regions, from polygons, but it strokes each ring
/// as an open path through its points (closing a ring is the data's job).
/// So a line passed as a one-ring polygon, with no fill, draws as exactly
/// that line: no closing segment, no coastline.
GlobeRegion linesRegion({
  required String id,
  required List<GlobeLine> lines,
  required Color color,
  required double width,
  required bool isVisible,
}) =>
    GlobeRegion(
      id: id,
      name: id,
      polygons: [
        for (final line in lines) [line],
      ],
      borderColor: color,
      borderWidth: width,
      isVisible: isVisible,
    );

/// Whether one of [pins] stands within [kCityClearOfPinDp] of [city] on a
/// globe of [globeRadius] logical pixels (the radius at the current zoom).
bool isCityUnderPin(
  GlobeCity city,
  List<GlobePin> pins, {
  required double globeRadius,
}) {
  final at = GlobeCoordinates(city.lat, city.lng);
  for (final pin in pins) {
    final degrees = angularDistanceDeg(at, GlobeCoordinates(pin.lat, pin.lng));
    if (degrees * math.pi / 180 * globeRadius < kCityClearOfPinDp) return true;
  }
  return false;
}
