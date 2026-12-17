import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_freshness.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 12);

  MemberLocation at(
    String uid, {
    Duration ago = Duration.zero,
    double accuracyM = 10,
  }) =>
      MemberLocation(
        uid: uid.uid,
        lat: 35.6595,
        lng: 139.7005,
        accuracyM: accuracyM,
        capturedAt: now.subtract(ago),
      );

  group('isApproximate (D4)', () {
    test('100 m is precise; anything above is approximate', () {
      expect(isApproximate(at('a', accuracyM: 100)), isFalse);
      expect(isApproximate(at('a', accuracyM: 100.5)), isTrue);
      expect(isApproximate(at('a', accuracyM: 2000)), isTrue);
    });
  });

  group('isStale (D7)', () {
    test('exactly 60 minutes is fresh; one second more is stale', () {
      expect(isStale(at('a', ago: kStaleAfter), now: now), isFalse);
      final justOver = at('a', ago: kStaleAfter + const Duration(seconds: 1));

      expect(isStale(justOver, now: now), isTrue);
    });

    test('a local-time now is compared in UTC', () {
      final fiveMinutesOld = at('a', ago: const Duration(minutes: 5));

      expect(isStale(fiveMinutesOld, now: now.toLocal()), isFalse);
    });
  });

  group('sortForDisplay (D8)', () {
    test('me first even when oldest, then newest first', () {
      final sorted = sortForDisplay(
        [
          at('dad', ago: const Duration(minutes: 38)),
          at('me', ago: const Duration(days: 1)),
          at('bea', ago: const Duration(days: 1)),
          at('mom', ago: const Duration(minutes: 4)),
        ],
        me: 'me'.uid,
      );

      expect(
        sorted.map((l) => l.uid.value).toList(),
        ['me', 'mom', 'dad', 'bea'],
      );
    });

    test('equal times sort by uid, and the result is unmodifiable', () {
      final sorted = sortForDisplay(
        [at('zed'), at('amy')],
        me: 'me'.uid,
      );

      expect(sorted.map((l) => l.uid.value).toList(), ['amy', 'zed']);
      expect(() => sorted.add(at('x')), throwsUnsupportedError);
    });
  });

  group('LocationFeed', () {
    test('isSharing and locationOf read the unfiltered list', () {
      final feed = LocationFeed(
        locations: [at('bob'), at('removed-member')],
        freshness: LocationFreshness.cached,
      );

      expect(feed.isSharing('bob'.uid), isTrue);
      expect(feed.isSharing('removed-member'.uid), isTrue);
      expect(feed.isSharing('alice'.uid), isFalse);
      expect(feed.locationOf('bob'.uid), at('bob'));
    });

    test('feeds with the same locations and freshness are equal', () {
      final a = LocationFeed(
        locations: [at('bob')],
        freshness: LocationFreshness.live,
      );
      final b = LocationFeed(
        locations: [at('bob')],
        freshness: LocationFreshness.live,
      );
      final cached = LocationFeed(
        locations: [at('bob')],
        freshness: LocationFreshness.cached,
      );

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(cached));
    });
  });

  group('live sharing clock', () {
    test('the first write is due and the next waits ten minutes', () {
      expect(kLiveShareWriteGap, const Duration(minutes: 10));
      expect(liveWriteDue(now: now, lastWriteAt: null), isTrue);
      expect(
        liveWriteDue(
          now: now,
          lastWriteAt: now.subtract(kLiveShareWriteGap),
        ),
        isTrue,
      );
      expect(
        liveWriteDue(
          now: now,
          lastWriteAt: now.subtract(
            kLiveShareWriteGap - const Duration(seconds: 1),
          ),
        ),
        isFalse,
      );
    });

    test('250 m is movement and 100 m is not', () {
      const lat = 35.6;
      final near = distanceMeters(
        fromLat: lat,
        fromLng: 139.7,
        toLat: lat + 0.001,
        toLng: 139.7,
      );
      final far = distanceMeters(
        fromLat: lat,
        fromLng: 139.7,
        toLat: lat + 0.003,
        toLng: 139.7,
      );
      expect(near, lessThan(kLiveMovementM));
      expect(far, greaterThan(kLiveMovementM));
    });

    test('expiry is the liveUntil instant', () {
      expect(liveShareExpired(now: now, liveUntil: now), isTrue);
      expect(
        liveShareExpired(
          now: now,
          liveUntil: now.add(const Duration(seconds: 1)),
        ),
        isFalse,
      );
    });

    test('a normal deadline is two hours and a short one is three minutes', () {
      expect(
        liveUntilFor(now, debugShort: false),
        now.add(kLiveShareMax),
      );
      expect(
        liveUntilFor(now, debugShort: true),
        now.add(kLiveShareDebugDuration),
      );
      expect(kLiveShareDebugDuration, const Duration(minutes: 3));
    });

    test('a member is not live once liveUntil is reached', () {
      final ahead = at('a');
      final live = MemberLocation(
        uid: ahead.uid,
        lat: ahead.lat,
        lng: ahead.lng,
        accuracyM: ahead.accuracyM,
        capturedAt: ahead.capturedAt,
        liveUntil: now.add(const Duration(minutes: 1)),
      );
      final ended = MemberLocation(
        uid: ahead.uid,
        lat: ahead.lat,
        lng: ahead.lng,
        accuracyM: ahead.accuracyM,
        capturedAt: ahead.capturedAt,
        liveUntil: now,
      );

      expect(isLiveShare(at('a'), now: now), isFalse);
      expect(isLiveShare(live, now: now), isTrue);
      expect(isLiveShare(ended, now: now), isFalse);
    });
  });
}
