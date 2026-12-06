import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_earth_globe/globe_coordinates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_flight.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/location_globe.dart';

void main() {
  const winnipeg = GlobeCoordinates(49.8951, -97.1384);
  const manila = GlobeCoordinates(14.5995, 120.9842);
  const tokyo = GlobeCoordinates(35.6762, 139.6503);

  group('angularDistanceDeg', () {
    test('zero for the same place, 180 for antipodes', () {
      expect(angularDistanceDeg(tokyo, tokyo), closeTo(0, 1e-9));
      expect(
        angularDistanceDeg(
          const GlobeCoordinates(0, 0),
          const GlobeCoordinates(0, 180),
        ),
        closeTo(180, 1e-9),
      );
    });

    test('known city pairs', () {
      expect(angularDistanceDeg(winnipeg, manila), closeTo(107.3, 0.2));
      expect(angularDistanceDeg(tokyo, manila), closeTo(26.9, 0.2));
    });
  });

  group('flyDip', () {
    test('no pull-back on the first flight', () {
      expect(flyDip(to: manila), 0);
    });

    test('grows with distance, up to the maximum', () {
      final shortHop = flyDip(from: tokyo, to: manila);
      final longHaul = flyDip(from: winnipeg, to: manila);

      expect(shortHop, greaterThan(0));
      expect(longHaul, greaterThan(shortHop));
      expect(
        flyDip(
          from: const GlobeCoordinates(0, 0),
          to: const GlobeCoordinates(0, 180),
        ),
        closeTo(kGlobeMaxDip, 1e-9),
      );
    });
  });

  group('flyZoomAt', () {
    test('starts at from, ends at to, and dips by the full dip halfway', () {
      expect(flyZoomAt(0, from: 0, to: 3, dip: 1.5), 0);
      expect(flyZoomAt(1, from: 0, to: 3, dip: 1.5), 3);
      expect(flyZoomAt(0.5, from: 0, to: 3, dip: 1.5), closeTo(0, 1e-9));
    });

    test('with no dip it is a straight line', () {
      expect(flyZoomAt(0.25, from: 1, to: 3, dip: 0), 1.5);
    });
  });

  test('the focus zoom sits inside the zoom range', () {
    expect(kGlobeFocusZoom, lessThanOrEqualTo(kGlobeMaxZoom));
  });

  test('the globe sees the panel as its screen, with a small touch slop', () {
    const outer = MediaQueryData(
      size: Size(412, 915),
      devicePixelRatio: 2.6,
      gestureSettings: DeviceGestureSettings(touchSlop: 18),
    );

    final data = globePanelMediaQuery(outer, const Size(412, 600));

    expect(data.size, const Size(412, 600));
    expect(data.gestureSettings.touchSlop, 4);
    expect(data.devicePixelRatio, 2.6);
  });
}
