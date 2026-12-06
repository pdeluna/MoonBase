import 'dart:math' as math;

import 'package:flutter_earth_globe/globe_coordinates.dart';

/// Zoom the globe flies to when it shows someone. Around 2,000 km across on
/// a phone: region scale. The bundled 3600×1800 texture (about 11 km per
/// pixel) blurs past this, so street level stays with Open in Maps.
const double kGlobeFocusZoom = 3;

/// The furthest a pinch can zoom in.
const double kGlobeMaxZoom = 4;

/// How long a flight takes, turning and zooming together.
const Duration kGlobeFlyDuration = Duration(milliseconds: 1200);

/// The most a flight pulls back halfway, in zoom levels, for a flight to
/// the far side of the Earth.
const double kGlobeMaxDip = 2;

/// Great-circle angle between [a] and [b], in degrees (0 to 180).
double angularDistanceDeg(GlobeCoordinates a, GlobeCoordinates b) {
  double rad(double degrees) => degrees * math.pi / 180;
  final sinHalfLat = math.sin(rad(b.latitude - a.latitude) / 2);
  final sinHalfLng = math.sin(rad(b.longitude - a.longitude) / 2);
  final h = sinHalfLat * sinHalfLat +
      math.cos(rad(a.latitude)) *
          math.cos(rad(b.latitude)) *
          sinHalfLng *
          sinHalfLng;
  return 2 * math.asin(math.sqrt(h.clamp(0.0, 1.0))) * 180 / math.pi;
}

/// How far a flight pulls back halfway: nothing for the first flight or a
/// short hop, up to [kGlobeMaxDip] for the far side.
double flyDip({GlobeCoordinates? from, required GlobeCoordinates to}) {
  if (from == null) return 0;
  return (angularDistanceDeg(from, to) / 180 * kGlobeMaxDip)
      .clamp(0.0, kGlobeMaxDip);
}

/// Zoom at flight progress [t] (0 to 1): a straight line from [from] to
/// [to], pulled back by [dip] at the halfway point.
double flyZoomAt(
  double t, {
  required double from,
  required double to,
  required double dip,
}) =>
    from + (to - from) * t - dip * 4 * t * (1 - t);
