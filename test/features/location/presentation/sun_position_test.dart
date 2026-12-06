import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/sun_position.dart';

void main() {
  group('subsolarPoint', () {
    test('the sun is over the Tropic of Cancer at the June solstice', () {
      final sun = subsolarPoint(DateTime.utc(2026, 6, 21, 12));

      expect(sun.latitude, closeTo(23.44, 0.1));
      expect(sun.longitude, closeTo(0.33, 0.3));
    });

    test('and over the Tropic of Capricorn at the December solstice', () {
      final sun = subsolarPoint(DateTime.utc(2026, 12, 21, 12));

      expect(sun.latitude, closeTo(-23.42, 0.1));
      expect(sun.longitude, closeTo(-0.54, 0.3));
    });

    test('over the equator at the March equinox, moving west 15° an hour',
        () {
      final noon = subsolarPoint(DateTime.utc(2026, 3, 20, 12));
      final evening = subsolarPoint(DateTime.utc(2026, 3, 20, 18));

      expect(noon.latitude, closeTo(-0.46, 0.3));
      expect(evening.longitude, closeTo(-87.98, 0.3));
      expect(noon.longitude - evening.longitude, closeTo(90, 0.2));
    });

    test('includes the equation of time', () {
      // Early November the sun runs 16 minutes ahead (4° west at noon UTC);
      // mid-February 14 minutes behind (3.5° east).
      expect(
        subsolarPoint(DateTime.utc(2026, 11, 3, 12)).longitude,
        closeTo(-4.09, 0.3),
      );
      expect(
        subsolarPoint(DateTime.utc(2026, 2, 11, 12)).longitude,
        closeTo(3.55, 0.3),
      );
    });

    test('stays within -180..180 and accepts local times', () {
      final lateUtc = subsolarPoint(DateTime.utc(2026, 12, 31, 23, 59));
      expect(lateUtc.longitude, inInclusiveRange(-180, 180));
      expect(lateUtc.longitude, closeTo(-179.08, 0.3));

      final asUtc = subsolarPoint(DateTime.utc(2026, 12, 6, 11, 18));
      final asLocal = subsolarPoint(DateTime.utc(2026, 12, 6, 11, 18).toLocal());
      expect(asLocal.longitude, closeTo(asUtc.longitude, 1e-9));
      expect(asLocal.latitude, closeTo(asUtc.latitude, 1e-9));
    });
  });

  test('packageSunPosition negates the longitude for the package shader', () {
    final time = DateTime.utc(2026, 12, 6, 11, 18);
    final sun = subsolarPoint(time);
    final forPackage = packageSunPosition(time);

    // 5:18 am in Winnipeg: the sun is over Africa, about 8° east.
    expect(sun.longitude, closeTo(8.3, 0.3));
    expect(forPackage.longitude, -sun.longitude);
    expect(forPackage.latitude, sun.latitude);
  });
}
