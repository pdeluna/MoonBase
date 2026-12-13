import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base_member.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_freshness.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/presentation/captured_ago.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_rows.dart';
import 'package:moonbase_skeleton/features/location/presentation/maps_uri.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 12);

  group('capturedAgo', () {
    String ago(Duration d) => capturedAgo(now.subtract(d), now: now);

    test('buckets', () {
      expect(ago(Duration.zero), 'just now');
      expect(ago(const Duration(seconds: 59)), 'just now');
      expect(ago(const Duration(minutes: 1)), '1 min ago');
      expect(ago(const Duration(minutes: 59)), '59 min ago');
      expect(ago(const Duration(hours: 1)), '1 h ago');
      expect(ago(const Duration(hours: 23, minutes: 59)), '23 h ago');
      expect(ago(const Duration(hours: 24)), 'yesterday');
      expect(ago(const Duration(hours: 48)), '2 days ago');
    });

    test('a reading slightly in the future reads as just now', () {
      expect(capturedAgo(now.add(const Duration(minutes: 3)), now: now),
          'just now');
    });

    test('a local-time now gives the same answer', () {
      expect(
        capturedAgo(now.subtract(const Duration(minutes: 4)),
            now: now.toLocal()),
        '4 min ago',
      );
    });
  });

  group('mapsSearchUri', () {
    test('carries only the coordinates, to six decimals', () {
      final uri = mapsSearchUri(lat: 35.6595, lng: 139.7005);

      expect(uri.scheme, 'https');
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/search/');
      expect(uri.queryParameters, {
        'api': '1',
        'query': '35.659500,139.700500',
      });
    });
  });

  group('buildLocationRows', () {
    final me = 'me'.uid;

    MemberLocation at(String uid, {Duration ago = Duration.zero, double accuracyM = 10}) =>
        MemberLocation(
          uid: uid.uid,
          lat: 35.6595,
          lng: 139.7005,
          accuracyM: accuracyM,
          capturedAt: now.subtract(ago),
        );

    BaseMember member(String uid, String nickname) => BaseMember(
          userId: uid.uid,
          role: 'member',
          nickname: nickname,
          joinedAt: DateTime.utc(2026),
        );

    LocationFeed feedOf(List<MemberLocation> locations) =>
        LocationFeed(locations: locations, freshness: LocationFreshness.live);

    test('you first, then newest first, with names and labels', () {
      final rows = buildLocationRows(
        feed: feedOf([
          at('dad', ago: const Duration(minutes: 38), accuracyM: 900),
          at('me', ago: const Duration(days: 1)),
          at('mom', ago: const Duration(minutes: 4)),
        ]),
        members: [
          member('me', 'Philip'),
          member('mom', 'Mom'),
          member('dad', 'Dad'),
        ],
        me: me,
        now: now,
      );

      expect(rows.map((r) => r.name).toList(), ['You', 'Mom', 'Dad']);
      expect(rows.map((r) => r.agoLabel).toList(), [
        'last updated yesterday',
        'last updated 4 min ago',
        'last updated 38 min ago',
      ]);
      expect(rows.map((r) => r.isMe).toList(), [true, false, false]);
      expect(rows.map((r) => r.isApproximate).toList(), [false, false, true]);
      expect(rows.map((r) => r.isStale).toList(), [true, false, false]);
    });

    test('once members load, a non-member\'s row is hidden', () {
      final rows = buildLocationRows(
        feed: feedOf([at('mom'), at('removed')]),
        members: [member('mom', 'Mom')],
        me: me,
        now: now,
      );

      expect(rows.map((r) => r.uid.value).toList(), ['mom']);
    });

    test('while members are unknown, every row shows with the fallback name',
        () {
      final rows = buildLocationRows(
        feed: feedOf([at('me'), at('mom')]),
        members: null,
        me: me,
        now: now,
      );

      expect(rows.map((r) => r.name).toList(), ['You', kUnknownMemberName]);
    });

    test('a blank nickname uses the fallback name', () {
      final rows = buildLocationRows(
        feed: feedOf([at('mom')]),
        members: [member('mom', '   ')],
        me: me,
        now: now,
      );

      expect(rows.single.name, kUnknownMemberName);
    });

    test('an empty feed gives no rows', () {
      expect(
        buildLocationRows(feed: feedOf([]), members: [], me: me, now: now),
        isEmpty,
      );
    });
  });
}
