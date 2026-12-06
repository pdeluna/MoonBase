import 'package:flutter_earth_globe/flutter_earth_globe_controller.dart';
import 'package:flutter_earth_globe/globe_coordinates.dart';
import 'package:flutter_earth_globe/point.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_pins.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_rows.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  LocationRow row(
    String uid, {
    String? name,
    bool isMe = false,
    bool isStale = false,
    double lat = 35.6595,
    String agoLabel = 'just now',
  }) =>
      LocationRow(
        uid: uid.uid,
        name: name ?? uid,
        isMe: isMe,
        lat: lat,
        lng: 139.7005,
        agoLabel: agoLabel,
        isApproximate: false,
        isStale: isStale,
      );

  GlobePin pin(String id, {double lat = 35.6595}) => GlobePin(
        id: id,
        lat: lat,
        lng: 139.7005,
        label: id,
        isMe: false,
        isStale: false,
      );

  Point pointFor(GlobePin p) => Point(
        id: p.id,
        coordinates: GlobeCoordinates(p.lat, p.lng),
      );

  group('globePinsFor', () {
    test('keeps row order, names and flags', () {
      final pins = globePinsFor([
        row('me', name: 'You', isMe: true),
        row('mom', name: 'Mom'),
        row('bea', name: 'Bea', isStale: true),
      ]);

      expect(pins.map((p) => p.label).toList(), ['You', 'Mom', 'Bea']);
      expect(pins.first.isMe, isTrue);
      expect(pins.last.isStale, isTrue);
    });

    test('a new "x ago" label alone does not change the pins', () {
      expect(
        globePinsFor([row('mom', agoLabel: '4 min ago')]),
        globePinsFor([row('mom', agoLabel: '5 min ago')]),
      );
    });
  });

  group('syncGlobePins', () {
    late FlutterEarthGlobeController controller;

    setUp(() => controller = FlutterEarthGlobeController());
    tearDown(() => controller.dispose());

    test('adds, moves and removes only what changed', () {
      final mom = pin('mom');
      final dad = pin('dad');
      syncGlobePins(
        controller: controller,
        from: const [],
        to: [mom, dad],
        pointFor: pointFor,
      );
      expect(controller.points.map((p) => p.id).toSet(), {'mom', 'dad'});
      final dadPoint = controller.points.firstWhere((p) => p.id == 'dad');

      final movedMom = pin('mom', lat: 14.5995);
      syncGlobePins(
        controller: controller,
        from: [mom, dad],
        to: [movedMom, dad],
        pointFor: pointFor,
      );
      expect(controller.points.length, 2);
      expect(
        controller.points.firstWhere((p) => p.id == 'mom').coordinates.latitude,
        14.5995,
      );
      expect(
        identical(controller.points.firstWhere((p) => p.id == 'dad'), dadPoint),
        isTrue,
      );

      syncGlobePins(
        controller: controller,
        from: [movedMom, dad],
        to: [dad],
        pointFor: pointFor,
      );
      expect(controller.points.map((p) => p.id).toList(), ['dad']);
    });
  });
}
