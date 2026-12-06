import 'dart:math' as math;

/// A point on Earth, in degrees.
typedef SunPosition = ({double latitude, double longitude});

/// Where the sun is directly overhead at [time]: NOAA's general solar
/// position formulas, good to a fraction of a degree. Unlike a plain
/// "15° per hour from noon", this includes the equation of time, which moves
/// the sun up to 4° east or west over the year.
SunPosition subsolarPoint(DateTime time) {
  final utc = time.toUtc();
  final startOfYear = DateTime.utc(utc.year);
  final daysInYear = DateTime.utc(utc.year + 1).difference(startOfYear).inDays;
  final dayOfYear = utc.difference(startOfYear).inDays + 1;
  final hours = utc.hour + utc.minute / 60 + utc.second / 3600;

  // The year as an angle, from 0 at midnight on 1 January.
  final g = 2 * math.pi / daysInYear * (dayOfYear - 1 + (hours - 12) / 24);

  final equationOfTimeMinutes = 229.18 *
      (0.000075 +
          0.001868 * math.cos(g) -
          0.032077 * math.sin(g) -
          0.014615 * math.cos(2 * g) -
          0.040849 * math.sin(2 * g));
  final declination = 0.006918 -
      0.399912 * math.cos(g) +
      0.070257 * math.sin(g) -
      0.006758 * math.cos(2 * g) +
      0.000907 * math.sin(2 * g) -
      0.002697 * math.cos(3 * g) +
      0.00148 * math.sin(3 * g);

  final longitude = -15 * (hours - 12 + equationOfTimeMinutes / 60);
  return (
    latitude: declination * 180 / math.pi,
    // Dart's % is never negative, so this lands in -180..180.
    longitude: (longitude + 180) % 360 - 180,
  );
}

/// [subsolarPoint] in the form `flutter_earth_globe` 2.3.0 needs (D10).
///
/// The package's shader works with longitudes that run the opposite way to
/// the map's. It flips the texture to make up for that, but not the day and
/// night test, so a sun passed as-is lights the mirror image of the real
/// day side. Passing the longitude negated puts daylight where it is.
SunPosition packageSunPosition(DateTime time) {
  final sun = subsolarPoint(time);
  return (latitude: sun.latitude, longitude: -sun.longitude);
}
