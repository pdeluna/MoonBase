import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/location/data/places/place_index.dart';

void main() {
  const shibuya = Place(35.6640, 139.6982, 'Shibuya');
  const shinjuku = Place(35.6938, 139.7034, 'Shinjuku');
  const makati = Place(14.5547, 121.0244, 'Makati City');
  const dateline = Place(-16.5, 179.9, 'Dateline');

  final index = PlaceIndex.fromPlaces([shibuya, shinjuku, makati, dateline]);

  test('finds the nearest place', () {
    expect(index.nearest(35.6595, 139.7005), 'Shibuya');
    expect(index.nearest(35.6900, 139.7000), 'Shinjuku');
    expect(index.nearest(14.5995, 120.9842), 'Makati City');
  });

  test('looks across cell edges', () {
    // 34.999 is in the cell below Shibuya's, but Shibuya is still nearest.
    final edge = PlaceIndex.fromPlaces([const Place(35.0001, 139.0, 'North')]);
    expect(edge.nearest(34.9999, 139.0), 'North');
  });

  test('wraps across the antimeridian', () {
    expect(index.nearest(-16.5, -179.9), 'Dateline');
  });

  test('nothing within the limit gives null', () {
    expect(index.nearest(0, 0), isNull);
    expect(index.nearest(35.6595, 139.7005, maxKm: 0.1), isNull);
    expect(PlaceIndex.fromPlaces(const []).nearest(35.6, 139.7), isNull);
  });

  test('distanceKm', () {
    expect(distanceKm(0, 0, 0, 1), closeTo(111.2, 0.2));
  });

  test('parsePlacesTsv skips malformed and out-of-range lines', () {
    final places = parsePlacesTsv(
      '35.6640\t139.6982\tShibuya\n'
      'bad line\n'
      '91.0\t0.0\tNowhere\n'
      '14.5547\t121.0244\t  \n'
      '14.5547\t121.0244\tMakati City\n',
    );

    expect(places.map((p) => p.name).toList(), ['Shibuya', 'Makati City']);
  });
}
