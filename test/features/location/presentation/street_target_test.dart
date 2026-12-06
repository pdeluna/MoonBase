import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_rows.dart';
import 'package:moonbase_skeleton/features/location/presentation/street/street_target.dart';

void main() {
  LocationRow row(String uid, {String? place, String ago = '4 min ago'}) =>
      LocationRow(
        uid: uid.uid,
        name: uid,
        isMe: uid == 'me',
        lat: 35.6595,
        lng: 139.7005,
        agoLabel: ago,
        isApproximate: false,
        isStale: false,
        place: place,
      );

  group('streetTarget', () {
    final rows = [row('me'), row('mom'), row('dad')];

    test('the member last picked', () {
      expect(streetTarget(rows, 'dad')!.uid.value, 'dad');
    });

    test('else the first row', () {
      expect(streetTarget(rows, null)!.uid.value, 'me');
      expect(streetTarget(rows, 'gone')!.uid.value, 'me');
    });

    test('nobody sharing gives null', () {
      expect(streetTarget(const [], 'mom'), isNull);
    });
  });

  group('streetSnippet', () {
    test('time and place', () {
      expect(streetSnippet(row('mom', place: 'Shibuya')), '4 min ago · near Shibuya');
    });

    test('time alone when the place is unknown', () {
      expect(streetSnippet(row('mom')), '4 min ago');
    });
  });
}
