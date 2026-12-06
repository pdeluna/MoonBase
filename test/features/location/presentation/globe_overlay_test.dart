import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_flight.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_overlay.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_overlay_layers.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_pin_style.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_pins.dart';

void main() {
  group('parseGlobeOverlay', () {
    const sample = '''
{"type":"FeatureCollection","features":[
 {"type":"Feature","properties":{"kind":"country_lines"},
  "geometry":{"type":"MultiLineString","coordinates":[[[-100,49],[-95,49]],[[-120,49],[-110,49]]]}},
 {"type":"Feature","properties":{"kind":"province_lines","country":"CAN"},
  "geometry":{"type":"MultiLineString","coordinates":[[[-101.36,49],[-102,60]]]}},
 {"type":"Feature","properties":{"kind":"city","name":"Winnipeg","country":"CAN","min_zoom":2.5,"side":"right"},
  "geometry":{"type":"Point","coordinates":[-97.14,49.9]}},
 {"type":"Feature","properties":{"kind":"city","name":"Ottawa","country":"CAN","min_zoom":2,"side":"left"},
  "geometry":{"type":"Point","coordinates":[-75.7,45.42]}},
 {"type":"Feature","properties":{"kind":"lakes"},
  "geometry":{"type":"MultiLineString","coordinates":[]}}
]}''';

    test('reads lines and cities, and skips kinds it does not know', () {
      final overlay = parseGlobeOverlay(sample);

      expect(overlay.countryLines, [
        [
          [-100.0, 49.0],
          [-95.0, 49.0],
        ],
        [
          [-120.0, 49.0],
          [-110.0, 49.0],
        ],
      ]);
      expect(overlay.provinceLines, hasLength(1));
      expect(overlay.cities.map((c) => c.name), ['Winnipeg', 'Ottawa']);

      final winnipeg = overlay.cities.first;
      expect(winnipeg.lat, 49.9);
      expect(winnipeg.lng, -97.14);
      expect(winnipeg.minZoom, 2.5);
      expect(winnipeg.labelOnLeft, isFalse);
      expect(overlay.cities.last.minZoom, 2.0);
      expect(overlay.cities.last.labelOnLeft, isTrue);
    });
  });

  group('the bundled overlay', () {
    late GlobeOverlay overlay;

    setUpAll(() {
      overlay = parseGlobeOverlay(File(kGlobeOverlayAsset).readAsStringSync());
    });

    test('has country lines, province lines and the major cities', () {
      expect(overlay.countryLines, isNotEmpty);
      expect(overlay.provinceLines, isNotEmpty);
      final names = overlay.cities.map((c) => c.name).toSet();
      expect(
        names,
        containsAll(['Tokyo', 'Manila', 'Cebu', 'Toronto', 'Winnipeg']),
      );
    });

    test('every Canadian province and territory has its capital', () {
      final names = overlay.cities.map((c) => c.name).toSet();
      expect(
        names,
        containsAll([
          'Victoria',
          'Edmonton',
          'Regina',
          'Winnipeg',
          'Toronto',
          'Québec',
          'Fredericton',
          'Halifax',
          'Charlottetown',
          "St. John's",
          'Whitehorse',
          'Yellowknife',
          'Iqaluit',
        ]),
      );
    });

    test('every line has two points or more, in range', () {
      for (final line in [...overlay.countryLines, ...overlay.provinceLines]) {
        expect(line.length, greaterThanOrEqualTo(2));
        for (final point in line) {
          expect(point[0], inInclusiveRange(-180, 180));
          expect(point[1], inInclusiveRange(-90, 90));
        }
      }
    });

    test('every city shows between the first label zoom and the max zoom', () {
      for (final city in overlay.cities) {
        expect(
          city.minZoom,
          inInclusiveRange(kLabelsFromZoom, kGlobeMaxZoom),
          reason: city.name,
        );
      }
    });
  });

  group('linesRegion', () {
    test('turns each line into a one-ring polygon with no fill', () {
      final lines = [
        [
          [-100.0, 49.0],
          [-95.0, 49.0],
        ],
        [
          [-120.0, 49.0],
          [-110.0, 49.0],
          [-110.0, 45.0],
        ],
      ];

      final region = linesRegion(
        id: kProvinceLinesId,
        lines: lines,
        color: kProvinceLineColor,
        width: kProvinceLineWidth,
        isVisible: false,
      );

      expect(region.id, kProvinceLinesId);
      expect(region.polygons, [
        [lines[0]],
        [lines[1]],
      ]);
      expect(region.fillColor, isNull);
      expect(region.borderColor, kProvinceLineColor);
      expect(region.borderWidth, kProvinceLineWidth);
      expect(region.isVisible, isFalse);
    });

    test('ids are already upper case, as the package stores them', () {
      expect(kCountryLinesId, kCountryLinesId.toUpperCase());
      expect(kProvinceLinesId, kProvinceLinesId.toUpperCase());
    });
  });

  group('isCityUnderPin', () {
    const winnipeg = GlobeCity(
      name: 'Winnipeg',
      lat: 49.9,
      lng: -97.14,
      minZoom: 2.5,
      labelOnLeft: false,
    );

    GlobePin pinAt(double lat, double lng) => GlobePin(
          id: 'mom',
          lat: lat,
          lng: lng,
          label: 'Mom',
          isMe: false,
          isStale: false,
        );

    test('a pin on the city counts as under it', () {
      expect(
        isCityUnderPin(winnipeg, [pinAt(49.9, -97.14)], globeRadius: 1300),
        isTrue,
      );
    });

    test('a pin across the world does not', () {
      expect(
        isCityUnderPin(winnipeg, [pinAt(14.6, 121.0)], globeRadius: 1300),
        isFalse,
      );
      expect(isCityUnderPin(winnipeg, const [], globeRadius: 1300), isFalse);
    });

    test('a pin 50 km away is under it zoomed out, not zoomed in', () {
      // 50 km north: 0.45 degrees of arc.
      final pin = pinAt(49.9 + 0.45, -97.14);
      // Zoom 2 on a phone: about 650 px radius, so 5 px apart.
      expect(isCityUnderPin(winnipeg, [pin], globeRadius: 650), isTrue);
      // Zoom 3: about 1,300 px radius, so 10 px apart.
      expect(isCityUnderPin(winnipeg, [pin], globeRadius: 1300), isTrue);
      // Zoom 4: about 2,600 px radius, so 20 px apart: clear.
      expect(isCityUnderPin(winnipeg, [pin], globeRadius: 2600), isFalse);
    });
  });
}
