import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart'
    as bases;
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_freshness.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/share_my_location.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/location_auto_refresh_host.dart';

final _sharedFix = DeviceFix(
  lat: 0,
  lng: 0,
  accuracyM: 1,
  capturedAt: DateTime.utc(2026, 1, 1),
);

class _MockShare extends Mock implements ShareMyLocation {}

void main() {
  final base = Base(
    id: 'base1'.bid,
    name: 'Family',
    ownerUserId: 'me'.uid,
    createdAt: DateTime.utc(2026),
  );

  late _MockShare share;
  late DateTime now;

  setUpAll(() {
    registerFallbackValue(
      ShareMyLocationParams(
        baseId: base.id,
        uid: 'me'.uid,
        mayAskPermission: false,
      ),
    );
  });

  setUp(() {
    share = _MockShare();
    now = DateTime.utc(2026, 12, 20, 12);
    when(() => share(any())).thenAnswer((_) async => Right(_sharedFix));
  });

  Future<void> pumpHost(
    WidgetTester tester, {
    required bool sharing,
    bool locationTabVisible = true,
  }) async {
    final feed = LocationFeed(
      locations: [
        if (sharing)
          MemberLocation(
            uid: 'me'.uid,
            lat: 49.8951,
            lng: -97.1384,
            accuracyM: 10,
            capturedAt: now,
          ),
      ],
      freshness: LocationFreshness.live,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bases.effectiveSelectedBaseProvider.overrideWith((ref) => base),
          currentUserIdProvider.overrideWithValue('me'),
          baseLocationFeedProvider
              .overrideWith((ref, baseId) => Stream.value(feed)),
          shareMyLocationUseCaseProvider.overrideWithValue(share),
          locationClockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp(
          home: LocationAutoRefreshHost(
            locationTabVisible: locationTabVisible,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  void resume(WidgetTester tester) {
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  testWidgets(
      'when my feed arrives on the Location tab, the first refresh may ask',
      (tester) async {
    await pumpHost(tester, sharing: true);

    final p = verify(() => share(captureAny())).captured.single
        as ShareMyLocationParams;
    expect(p.baseId, base.id);
    expect(p.mayAskPermission, isTrue);
  });

  testWidgets('another tab refreshes without asking; opening Location asks',
      (tester) async {
    final feed = LocationFeed(
      locations: [
        MemberLocation(
          uid: 'me'.uid,
          lat: 49.8951,
          lng: -97.1384,
          accuracyM: 10,
          capturedAt: now,
        ),
      ],
      freshness: LocationFreshness.live,
    );
    var locationTabVisible = false;
    late StateSetter setHost;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bases.effectiveSelectedBaseProvider.overrideWith((ref) => base),
          currentUserIdProvider.overrideWithValue('me'),
          baseLocationFeedProvider
              .overrideWith((ref, baseId) => Stream.value(feed)),
          shareMyLocationUseCaseProvider.overrideWithValue(share),
          locationClockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              setHost = setState;
              return LocationAutoRefreshHost(
                locationTabVisible: locationTabVisible,
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final first = verify(() => share(captureAny())).captured.single
        as ShareMyLocationParams;
    expect(first.mayAskPermission, isFalse);

    setHost(() => locationTabVisible = true);
    await tester.pump();

    final again = verify(() => share(captureAny())).captured.last
        as ShareMyLocationParams;
    expect(again.mayAskPermission, isTrue);
  });

  testWidgets('not sharing: never refreshes, even on resume', (tester) async {
    await pumpHost(tester, sharing: false);
    resume(tester);
    await tester.pump();

    verifyNever(() => share(any()));
  });

  testWidgets('a resume inside the throttle does nothing; after it, refreshes',
      (tester) async {
    await pumpHost(tester, sharing: true);
    verify(() => share(any())).called(1);

    now = now.add(kAutoRefreshThrottle - const Duration(seconds: 1));
    resume(tester);
    await tester.pump();
    verifyNever(() => share(any()));

    now = now.add(const Duration(seconds: 1));
    resume(tester);
    await tester.pump();
    final again = verify(() => share(captureAny())).captured.single
        as ShareMyLocationParams;
    expect(again.mayAskPermission, isFalse);
  });
}
