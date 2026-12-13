import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/data/models/member_location_model.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';

void main() {
  final capturedAt = DateTime.utc(2026, 12, 20, 9, 30);
  final fix = DeviceFix(
    lat: 35.6595,
    lng: 139.7005,
    accuracyM: 12.5,
    capturedAt: capturedAt,
  );

  Map<String, dynamic> stored([
    Map<String, dynamic> overrides = const <String, dynamic>{},
  ]) =>
      <String, dynamic>{
        'lat': 35.6595,
        'lng': 139.7005,
        'accuracyM': 12.5,
        'capturedAt': Timestamp.fromDate(capturedAt),
        'updatedAt':
            Timestamp.fromDate(capturedAt.add(const Duration(seconds: 3))),
        'schemaVersion': 1,
        ...overrides,
      };

  group('toFirestore', () {
    test('writes exactly the six keys the rules allow', () {
      final map = MemberLocationModel.toFirestore(fix);

      expect(map.keys.toSet(), {
        'lat',
        'lng',
        'accuracyM',
        'capturedAt',
        'updatedAt',
        'schemaVersion',
      });
      expect(map['lat'], 35.6595);
      expect(map['lng'], 139.7005);
      expect(map['accuracyM'], 12.5);
      expect(map['capturedAt'], Timestamp.fromDate(capturedAt));
      expect(map['updatedAt'], isA<FieldValue>());
      expect(map['schemaVersion'], 1);
    });

    test('a live share adds liveUntil and nothing else', () {
      final until = DateTime.utc(2026, 12, 20, 11, 30);
      final map = MemberLocationModel.toFirestore(fix, liveUntil: until);

      expect(map.keys.toSet(), {
        'lat',
        'lng',
        'accuracyM',
        'capturedAt',
        'updatedAt',
        'schemaVersion',
        'liveUntil',
      });
      expect(map['liveUntil'], Timestamp.fromDate(until));
    });

    test('a local-time capturedAt is written as the same instant', () {
      final local = DeviceFix(
        lat: fix.lat,
        lng: fix.lng,
        accuracyM: fix.accuracyM,
        capturedAt: capturedAt.toLocal(),
      );

      expect(
        MemberLocationModel.toFirestore(local)['capturedAt'],
        Timestamp.fromDate(capturedAt),
      );
    });
  });

  group('fromFirestore', () {
    test('reads a stored doc as a MemberLocation in UTC', () {
      final location = MemberLocationModel.fromFirestore('bob', stored());

      expect(
        location,
        MemberLocation(
          uid: 'bob'.uid,
          lat: 35.6595,
          lng: 139.7005,
          accuracyM: 12.5,
          capturedAt: capturedAt,
        ),
      );
      expect(location!.capturedAt.isUtc, isTrue);
      expect(location.liveUntil, isNull);
    });

    test('reads liveUntil in UTC and ignores a non-timestamp', () {
      final until = DateTime.utc(2026, 12, 20, 11, 30);
      final live = MemberLocationModel.fromFirestore(
        'bob',
        stored(<String, dynamic>{'liveUntil': Timestamp.fromDate(until)}),
      );
      final ignored = MemberLocationModel.fromFirestore(
        'bob',
        stored(<String, dynamic>{'liveUntil': 'later'}),
      );

      expect(live!.liveUntil, until);
      expect(live.liveUntil!.isUtc, isTrue);
      expect(ignored, isNotNull);
      expect(ignored!.liveUntil, isNull);
    });

    test('a pending local write (updatedAt still null) reads fine', () {
      expect(
        MemberLocationModel.fromFirestore(
          'bob',
          stored(<String, dynamic>{'updatedAt': null}),
        ),
        isNotNull,
      );
    });

    test('integer coordinates and accuracy read as doubles', () {
      final location = MemberLocationModel.fromFirestore(
        'bob',
        stored(<String, dynamic>{'lat': 50, 'lng': -97, 'accuracyM': 0}),
      );

      expect(location!.lat, 50.0);
      expect(location.lng, -97.0);
      expect(location.accuracyM, 0.0);
    });

    test('a doc this build cannot read is skipped (null)', () {
      final unreadable = <Map<String, dynamic>>[
        {'schemaVersion': 2},
        {'schemaVersion': null},
        {'lat': null},
        {'lat': '35.6'},
        {'lng': null},
        {'accuracyM': '12'},
        {'capturedAt': null},
        {'capturedAt': 1700000000000},
      ];

      for (final overrides in unreadable) {
        expect(
          MemberLocationModel.fromFirestore('bob', stored(overrides)),
          isNull,
          reason: '$overrides',
        );
      }
      expect(MemberLocationModel.fromFirestore('', stored()), isNull);
    });
  });
}
