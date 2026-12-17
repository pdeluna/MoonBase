import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/current_user_id_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base_member.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart'
    as bases;
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/domain/usecases/send_message.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/chat_providers.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/device_fix.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_request.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_freshness.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/domain/failures/location_failures.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/device_location.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/live_location_foreground_service.dart';
import 'package:moonbase_skeleton/features/location/domain/repositories/location_repository.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/ask_location_update.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/clear_live_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/publish_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/share_my_location.dart';
import 'package:moonbase_skeleton/features/location/domain/usecases/stop_sharing_location.dart';
import 'package:moonbase_skeleton/features/location/presentation/controllers/live_location_controller.dart';
import 'package:moonbase_skeleton/features/location/data/places/place_index.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/location_launch.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_tab_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/location_view_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/providers/place_providers.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/location_row_tile.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/location_tab.dart';
import 'package:moonbase_skeleton/features/location/presentation/widgets/share_location_dialog.dart';

final _sharedFix = DeviceFix(
  lat: 0,
  lng: 0,
  accuracyM: 1,
  capturedAt: DateTime.utc(2026, 1, 1),
);

class _MockShare extends Mock implements ShareMyLocation {}

class _MockStop extends Mock implements StopSharingLocation {}

void main() {
  final now = DateTime.utc(2026, 12, 20, 12);
  final base = Base(
    id: 'base1'.bid,
    name: 'Family',
    ownerUserId: 'mom'.uid,
    createdAt: DateTime.utc(2026),
  );

  late _MockShare share;
  late _MockStop stop;
  late List<Uri> launched;

  setUpAll(() {
    registerFallbackValue(
      ShareMyLocationParams(
        baseId: base.id,
        uid: 'me'.uid,
        mayAskPermission: false,
      ),
    );
    registerFallbackValue(
      StopSharingLocationParams(baseId: base.id, uid: 'me'.uid),
    );
  });

  setUp(() {
    share = _MockShare();
    stop = _MockStop();
    launched = [];
    when(() => share(any())).thenAnswer((_) async => Right(_sharedFix));
    when(() => stop(any())).thenAnswer((_) async => const Right(null));
  });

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

  BaseMember member(String uid, String nickname) => BaseMember(
        userId: uid.uid,
        role: 'member',
        nickname: nickname,
        joinedAt: DateTime.utc(2026),
      );

  Future<void> pumpTab(
    WidgetTester tester, {
    List<MemberLocation> locations = const [],
    Base? selected,
    bool noBase = false,
    DeviceLocation? device,
    SendMessage? sendChat,
    List<LocationRequest> requests = const [],
    AskLocationUpdate? askUpdate,
    bool street = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 2700);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final feed = LocationFeed(
      locations: locations,
      freshness: LocationFreshness.live,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          locationGlobeEnabledProvider.overrideWithValue(false),
          locationStreetMapEnabledProvider.overrideWithValue(false),
          bases.effectiveSelectedBaseProvider
              .overrideWith((ref) => noBase ? null : (selected ?? base)),
          currentUserIdProvider.overrideWithValue('me'),
          baseLocationFeedProvider
              .overrideWith((ref, baseId) => Stream.value(feed)),
          locationMembersProvider.overrideWith(
            (ref, baseId) async => [
              member('me', 'Philip'),
              member('mom', 'Mom'),
              member('dad', 'Dad'),
            ],
          ),
          locationNowProvider.overrideWith((ref) => Stream.value(now)),
          locationClockProvider.overrideWithValue(() => now),
          shareMyLocationUseCaseProvider.overrideWithValue(share),
          stopSharingLocationUseCaseProvider.overrideWithValue(stop),
          askLocationUpdateUseCaseProvider.overrideWithValue(
            askUpdate ?? AskLocationUpdate(_QuietLocationRepository()),
          ),
          locationRequestsProvider.overrideWith(
            (ref, baseId) => Stream.value(requests),
          ),
          if (street)
            locationViewProvider.overrideWith((ref) => LocationView.street),
          liveLocationControllerProvider.overrideWith(
            (ref) => LiveLocationController(
              share: share,
              publish: PublishLocation(_QuietLocationRepository()),
              clear: ClearLiveLocation(_QuietLocationRepository()),
              device: _QuietDeviceLocation(),
              service: _QuietLiveService(),
              now: () => now,
              debugShort: () => false,
            ),
          ),
          mapsLauncherProvider.overrideWithValue((uri) async {
            launched.add(uri);
            return true;
          }),
          placeIndexProvider.overrideWith(
            (ref) async => PlaceIndex.fromPlaces(
              const [Place(35.6640, 139.6982, 'Shibuya')],
            ),
          ),
          if (device != null) deviceLocationProvider.overrideWithValue(device),
          if (sendChat != null)
            sendMessageUseCaseProvider.overrideWithValue(sendChat),
        ],
        child: const MaterialApp(home: Scaffold(body: LocationTab())),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  LocationShareMode selectedMode(WidgetTester tester) => tester
      .widget<SegmentedButton<LocationShareMode>>(
        find.byKey(const Key('location-share-mode')),
      )
      .selected
      .single;

  testWidgets('with no base selected, asks the user to pick one',
      (tester) async {
    await pumpTab(tester, noBase: true);

    expect(find.text(LocationTab.noBaseCopy), findsOneWidget);
  });

  testWidgets('the switch reads the feed: off without my doc', (tester) async {
    await pumpTab(tester, locations: [at('mom')]);

    expect(selectedMode(tester), LocationShareMode.off);
    expect(find.text(LocationTab.offHelper('Family')), findsOneWidget);
    expect(find.text(LocationTab.liveSubtitle), findsNothing);
  });

  testWidgets('the switch reads the feed: on with my doc', (tester) async {
    await pumpTab(tester, locations: [at('me')]);

    expect(selectedMode(tester), LocationShareMode.sharing);
    expect(find.text(LocationTab.sharingHelper), findsOneWidget);
  });

  testWidgets('turning on asks first, and Cancel shares nothing',
      (tester) async {
    await pumpTab(tester);

    await tester.tap(find.byKey(const Key('location-mode-sharing')));
    await tester.pumpAndSettle();
    expect(find.text(ShareLocationDialog.title), findsOneWidget);
    expect(find.text(ShareLocationDialog.whoCopy('Family')), findsOneWidget);

    await tester.tap(find.text(ShareLocationDialog.cancelLabel));
    await tester.pumpAndSettle();

    verifyNever(() => share(any()));
  });

  testWidgets('Share in the dialog shares, and may ask for permission',
      (tester) async {
    await pumpTab(tester);

    await tester.tap(find.byKey(const Key('location-mode-sharing')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ShareLocationDialog.shareLabel));
    await tester.pumpAndSettle();

    final p = verify(() => share(captureAny())).captured.single
        as ShareMyLocationParams;
    expect(p.baseId, base.id);
    expect(p.uid, 'me'.uid);
    expect(p.mayAskPermission, isTrue);
  });

  testWidgets('turning off stops sharing with no dialog', (tester) async {
    await pumpTab(tester, locations: [at('me')]);

    await tester.tap(find.byKey(const Key('location-mode-off')));
    await tester.pumpAndSettle();

    expect(find.text(ShareLocationDialog.title), findsNothing);
    verify(() => stop(any())).called(1);
  });

  testWidgets('rows: you first, names, labels, approx, stale rows dimmed',
      (tester) async {
    await pumpTab(
      tester,
      locations: [
        at('dad', ago: const Duration(minutes: 38), accuracyM: 900),
        at('mom', ago: const Duration(hours: 3)),
        at('me', ago: const Duration(minutes: 1)),
      ],
    );

    double topOf(String uid) =>
        tester.getTopLeft(find.byKey(ValueKey('location-row-$uid'))).dy;
    expect(topOf('me'), lessThan(topOf('dad')));
    expect(topOf('dad'), lessThan(topOf('mom')));
    for (final name in ['You', 'Dad', 'Mom']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(
      find.text(LocationRowTile.placeText('Shibuya')),
      findsNWidgets(3),
    );
    expect(find.text('last updated 1 min ago'), findsOneWidget);
    expect(find.text('last updated 38 min ago'), findsOneWidget);
    expect(find.text('last updated 3 h ago'), findsOneWidget);
    expect(find.text(LocationRowTile.approxLabel), findsOneWidget);

    double opacityOf(String uid) => tester
        .widget<Opacity>(
          find
              .ancestor(
                of: find.byKey(ValueKey('location-row-$uid')),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;
    final opacities = [opacityOf('me'), opacityOf('dad'), opacityOf('mom')];
    expect(opacities, [1.0, 1.0, LocationRowTile.staleOpacity]);
  });

  testWidgets('nobody sharing shows the empty message', (tester) async {
    await pumpTab(tester);

    expect(find.text(LocationTab.nobodyCopy), findsOneWidget);
  });

  testWidgets('the list takes the bottom quarter of the tab', (tester) async {
    await pumpTab(tester, locations: [at('me'), at('mom'), at('dad')]);

    final tab = tester.getSize(find.byType(LocationTab));
    final list = tester.getSize(find.byKey(const Key('location-list')));

    expect(list.height, closeTo(tab.height / 4, 1));
  });

  testWidgets('Street switches the top view to the street map and back',
      (tester) async {
    await pumpTab(tester, locations: [at('me'), at('mom')]);

    expect(find.text(LocationTab.streetLabel), findsOneWidget);
    await tester.tap(find.byKey(const Key('location-view-toggle')));
    await tester.pump();
    expect(
      find.byKey(const Key('location-street-placeholder')),
      findsOneWidget,
    );
    expect(find.text(LocationTab.globeLabel), findsOneWidget);

    await tester.tap(find.byKey(const Key('location-view-toggle')));
    await tester.pump();
    expect(
      find.byKey(const Key('location-street-placeholder')),
      findsNothing,
    );
  });

  testWidgets('no Street button when nobody is sharing', (tester) async {
    await pumpTab(tester);

    expect(find.byKey(const Key('location-view-toggle')), findsNothing);
  });

  testWidgets('Open in Maps launches the coordinates link', (tester) async {
    await pumpTab(tester, locations: [at('mom')]);

    await tester.tap(find.byTooltip(LocationRowTile.openMapsLabel));
    await tester.pump();

    expect(launched.single.queryParameters['query'], '35.659500,139.700500');
  });

  testWidgets('tapping a row asks the globe to face that member',
      (tester) async {
    await pumpTab(tester, locations: [at('mom')]);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(LocationTab)));
    final seen = <({String id, int seq})?>[];
    final sub = container.listen<({String id, int seq})?>(
      locationGlobeFocusProvider,
      (previous, next) => seen.add(next),
    );

    await tester.tap(find.text('Mom'));
    await tester.pump();
    await tester.tap(find.text('Mom'));
    await tester.pump();

    expect(seen, [(id: 'mom', seq: 1), (id: 'mom', seq: 2)]);
    sub.close();
  });

  Future<void> shareFailingWith(WidgetTester tester, Failure failure) async {
    when(() => share(any())).thenAnswer((_) async => Left(failure));
    await pumpTab(tester);
    await tester.tap(find.byKey(const Key('location-mode-sharing')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ShareLocationDialog.shareLabel));
    await tester.pumpAndSettle();
  }

  testWidgets('location services off: the snackbar offers Open settings',
      (tester) async {
    await shareFailingWith(tester, const LocationServicesOffFailure());

    expect(
      find.text(const LocationServicesOffFailure().message),
      findsOneWidget,
    );
    expect(find.text(LocationTab.openSettingsLabel), findsOneWidget);
  });

  testWidgets('permission refused: the snackbar offers Try again',
      (tester) async {
    await shareFailingWith(tester, const LocationPermissionFailure());

    expect(find.text(LocationTab.tryAgainLabel), findsOneWidget);
  });

  testWidgets('a rules denial gets no settings button (D5)', (tester) async {
    await shareFailingWith(tester, const PermissionDeniedFailure());

    expect(find.text(LocationTab.openSettingsLabel), findsNothing);
    expect(find.text(LocationTab.tryAgainLabel), findsNothing);
  });

  testWidgets('a timed-out write says it was saved on this phone (A3)',
      (tester) async {
    await shareFailingWith(tester, const NetworkTimeoutFailure());

    expect(find.text(LocationTab.queuedCopy), findsOneWidget);
  });

  testWidgets('Off to Live asks, then starts live', (tester) async {
    await pumpTab(tester);

    await tester.tap(find.byKey(const Key('location-mode-live')));
    await tester.pumpAndSettle();
    expect(find.text(ShareLocationDialog.title), findsOneWidget);

    await tester.tap(find.text(ShareLocationDialog.cancelLabel));
    await tester.pumpAndSettle();
    verifyNever(() => share(any()));

    await tester.tap(find.byKey(const Key('location-mode-live')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ShareLocationDialog.shareLabel));
    await tester.pumpAndSettle();

    final captured = verify(() => share(captureAny())).captured;
    expect(captured, hasLength(2));
    expect((captured[0] as ShareMyLocationParams).liveUntil, isNull);
    expect((captured[1] as ShareMyLocationParams).liveUntil, isNotNull);
  });

  testWidgets('Sharing to Live turns live on with no dialog', (tester) async {
    await pumpTab(tester, locations: [at('me')]);

    await tester.tap(find.byKey(const Key('location-mode-live')));
    await tester.pumpAndSettle();

    expect(find.text(ShareLocationDialog.title), findsNothing);
    final params = verify(() => share(captureAny())).captured.single
        as ShareMyLocationParams;
    expect(params.liveUntil, isNotNull);
    verifyNever(() => stop(any()));
  });

  testWidgets('Live to Sharing turns live off and keeps the share',
      (tester) async {
    await pumpTab(
      tester,
      locations: [
        MemberLocation(
          uid: 'me'.uid,
          lat: 35.6595,
          lng: 139.7005,
          accuracyM: 10,
          capturedAt: now,
          liveUntil: now.add(const Duration(hours: 1)),
        ),
      ],
    );
    final container =
        ProviderScope.containerOf(tester.element(find.byType(LocationTab)));
    await container.read(liveLocationControllerProvider.notifier).turnOn(
          baseId: base.id,
          uid: 'me'.uid,
          baseName: 'Family',
        );
    await tester.pumpAndSettle();
    clearInteractions(share);

    await tester.tap(find.byKey(const Key('location-mode-sharing')));
    await tester.pumpAndSettle();

    expect(
      container.read(liveLocationControllerProvider).isOnFor(base.id),
      isFalse,
    );
    verifyNever(() => share(any()));
    verifyNever(() => stop(any()));
    expect(find.text(ShareLocationDialog.title), findsNothing);
  });

  testWidgets('the control shows a spinner and ignores taps while busy',
      (tester) async {
    final pending = Completer<Either<Failure, DeviceFix>>();
    when(() => share(any())).thenAnswer((_) => pending.future);
    await pumpTab(tester);

    await tester.tap(find.byKey(const Key('location-mode-sharing')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ShareLocationDialog.shareLabel));
    await tester.pump();

    expect(find.byKey(const Key('location-share-busy')), findsOneWidget);
    expect(
      tester
          .widget<SegmentedButton<LocationShareMode>>(
            find.byKey(const Key('location-share-mode')),
          )
          .onSelectionChanged,
      isNull,
    );

    pending.complete(Right(_sharedFix));
    await tester.pumpAndSettle();
  });

  testWidgets('the info button shows the long explanation', (tester) async {
    await pumpTab(tester);

    expect(find.text(LocationTab.liveSubtitle), findsNothing);
    await tester.tap(find.byKey(const Key('location-share-info')));
    await tester.pumpAndSettle();

    expect(find.text(LocationTab.sheetTitle), findsOneWidget);
    expect(find.text(LocationTab.shareSubtitle), findsOneWidget);
    expect(find.text(LocationTab.liveSubtitle), findsOneWidget);
  });

  testWidgets('a future liveUntil turns the switch on and labels the row',
      (tester) async {
    await pumpTab(
      tester,
      locations: [
        MemberLocation(
          uid: 'me'.uid,
          lat: 35.6595,
          lng: 139.7005,
          accuracyM: 10,
          capturedAt: now,
          liveUntil: now.add(const Duration(hours: 1)),
        ),
      ],
    );

    expect(selectedMode(tester), LocationShareMode.live);
    expect(find.text(LocationTab.liveHelper), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('location-row-me')),
        matching: find.text(LocationRowTile.liveLabel),
      ),
      findsOneWidget,
    );
    expect(find.text('updated just now'), findsOneWidget);
  });

  testWidgets('the share control is one row and one line', (tester) async {
    await pumpTab(tester);

    expect(
      tester.getSize(find.byKey(const Key('location-share-card'))).height,
      lessThan(80),
    );
  });

  testWidgets('pull to refresh while live keeps liveUntil', (tester) async {
    final until = now.add(const Duration(hours: 1));
    await pumpTab(
      tester,
      locations: [
        MemberLocation(
          uid: 'me'.uid,
          lat: 35.6595,
          lng: 139.7005,
          accuracyM: 10,
          capturedAt: now,
          liveUntil: until,
        ),
      ],
    );

    await tester.fling(
      find.byKey(const Key('location-list')),
      const Offset(0, 300),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final params = verify(() => share(captureAny())).captured.last
        as ShareMyLocationParams;
    expect(params.liveUntil, until);
  });

  testWidgets('cancel does not ask for a fix or post a message',
      (tester) async {
    final device = _RecordingDevice();
    final sendChat = _MockSend();
    registerFallbackValue(
      SendMessageParams(
        baseId: base.id,
        userId: 'me'.uid,
        content: 'x',
      ),
    );
    when(() => sendChat(any())).thenAnswer(
      (_) async => Right(
        Message(
          id: 'm1'.mid,
          baseId: base.id,
          userId: 'me'.uid,
          content: 'x',
          createdAt: now,
        ),
      ),
    );
    await pumpTab(tester, device: device, sendChat: sendChat);

    await tester.tap(find.byKey(const Key('location-send-to-chat')));
    await tester.pumpAndSettle();
    expect(find.text(LocationTab.sendToChatPrompt('Family')), findsOneWidget);
    await tester.tap(find.text(ShareLocationDialog.cancelLabel));
    await tester.pumpAndSettle();

    expect(device.calls, 0);
    verifyNever(() => sendChat(any()));
    verifyNever(() => share(any()));
  });

  testWidgets('send posts one fix without turning sharing on', (tester) async {
    final device = _RecordingDevice();
    final sendChat = _MockSend();
    registerFallbackValue(
      SendMessageParams(
        baseId: base.id,
        userId: 'me'.uid,
        content: 'x',
      ),
    );
    when(() => sendChat(any())).thenAnswer(
      (_) async => Right(
        Message(
          id: 'm1'.mid,
          baseId: base.id,
          userId: 'me'.uid,
          content: 'x',
          createdAt: now,
        ),
      ),
    );
    await pumpTab(tester, device: device, sendChat: sendChat);

    await tester.tap(find.byKey(const Key('location-send-to-chat')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(LocationTab.sendToChatButton));
    await tester.pumpAndSettle();

    expect(device.calls, 1);
    expect(device.asked, isTrue);
    final params = verify(() => sendChat(captureAny())).captured.single
        as SendMessageParams;
    expect(params.content, '📍 Near Shibuya');
    expect(params.location!.lat, 35.6595);
    expect(params.location!.accuracyM, 8);
    verifyNever(() => share(any()));
  });

  testWidgets('a shared point opens the street view', (tester) async {
    await pumpTab(tester);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(LocationTab)));
    container.read(sharedMapPointProvider.notifier).state =
        const SharedMapPoint(lat: 1, lng: 2, label: 'Shared location');
    await tester.pump();
    await tester.pump();
    expect(
        find.byKey(const Key('location-street-placeholder')), findsOneWidget);
  });

  testWidgets('ask shows how many were pinged, then the cooldown',
      (tester) async {
    final asking = _CountingAsk();
    await pumpTab(
      tester,
      locations: [at('me'), at('mom'), at('dad')],
      askUpdate: asking,
    );
    expect(find.text(LocationTab.pingMembersLabel), findsOneWidget);

    await tester.tap(find.byKey(const Key('location-ask-everyone')));
    await tester.pump();
    await tester.pump();

    expect(asking.calls, 1);
    expect(find.text(LocationTab.pingedLabel(2)), findsOneWidget);
    expect(
      find.text(LocationTab.pingCooldownLabel(askedAt: now, now: now)),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('location-ask-everyone')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a recent ask shows the cooldown on the button', (tester) async {
    final askedAt = now.subtract(const Duration(minutes: 2));
    await pumpTab(
      tester,
      requests: [
        LocationRequest(requesterUid: 'me'.uid, requestedAt: askedAt),
      ],
    );
    expect(
      find.text(LocationTab.pingCooldownLabel(askedAt: askedAt, now: now)),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('location-ask-everyone')))
          .onPressed,
      isNull,
    );
    expect(
      now.difference(askedAt) < kLocationRequestCooldown + kLocationAskClockPad,
      isTrue,
    );
  });

  testWidgets('a denied ask while my request is recent shows the cooldown',
      (tester) async {
    final askedAt = now.subtract(const Duration(minutes: 5, seconds: 40));
    await pumpTab(
      tester,
      requests: [
        LocationRequest(requesterUid: 'me'.uid, requestedAt: askedAt),
      ],
      askUpdate: _FailingAsk(const Left(PermissionDeniedFailure())),
    );
    expect(find.text(LocationTab.pingMembersLabel), findsOneWidget);

    await tester.tap(find.byKey(const Key('location-ask-everyone')));
    await tester.pump();
    await tester.pump();

    expect(find.text("You don't have permission to do that."), findsNothing);
    expect(find.text(LocationTab.pingFailedCopy), findsNothing);
    expect(find.text('📣 1 min'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('location-ask-everyone')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a denied ask with no recent request says to try again',
      (tester) async {
    await pumpTab(
      tester,
      askUpdate: _FailingAsk(const Left(PermissionDeniedFailure())),
    );

    await tester.tap(find.byKey(const Key('location-ask-everyone')));
    await tester.pump();
    await tester.pump();

    expect(find.text("You don't have permission to do that."), findsNothing);
    expect(find.text(LocationTab.pingFailedCopy), findsOneWidget);
    expect(find.text(LocationTab.pingMembersLabel), findsOneWidget);
  });

  testWidgets('map actions fit a 360 dp street view', (tester) async {
    await pumpTab(
      tester,
      locations: [at('me')],
      street: true,
    );
    expect(tester.takeException(), isNull);
    expect(
        find.byKey(const Key('location-street-placeholder')), findsOneWidget);
    expect(find.text(LocationTab.globeLabel), findsOneWidget);
    expect(find.text(LocationTab.sendButtonLabel), findsOneWidget);
    expect(find.text(LocationTab.pingMembersLabel), findsOneWidget);
  });
}

class _QuietLocationRepository implements LocationRepository {
  @override
  Stream<LocationFeed> watchLocations({required BaseId baseId}) =>
      const Stream.empty();

  @override
  Future<Either<Failure, void>> shareLocation({
    required BaseId baseId,
    required UserId uid,
    required DeviceFix fix,
    DateTime? liveUntil,
  }) async =>
      const Right(null);

  @override
  Future<Either<Failure, void>> clearLiveUntil({
    required BaseId baseId,
    required UserId uid,
  }) async =>
      const Right(null);

  @override
  Future<Either<Failure, void>> stopSharing({
    required BaseId baseId,
    required UserId uid,
  }) async =>
      const Right(null);

  @override
  Future<Either<Failure, void>> askForUpdate({
    required BaseId baseId,
    required UserId uid,
  }) async =>
      const Right(null);

  @override
  Stream<List<LocationRequest>> watchLocationRequests(
          {required BaseId baseId}) =>
      const Stream.empty();
}

class _CountingAsk extends AskLocationUpdate {
  _CountingAsk() : super(_QuietLocationRepository());

  var calls = 0;

  @override
  Future<Either<Failure, void>> call(AskLocationUpdateParams params) async {
    calls++;
    return const Right(null);
  }
}

class _FailingAsk extends AskLocationUpdate {
  _FailingAsk(this.result) : super(_QuietLocationRepository());

  final Either<Failure, void> result;

  @override
  Future<Either<Failure, void>> call(AskLocationUpdateParams params) async =>
      result;
}

class _MockSend extends Mock implements SendMessage {}

class _RecordingDevice implements DeviceLocation {
  int calls = 0;
  bool? asked;

  @override
  Future<Either<Failure, DeviceFix>> currentFix({
    required bool mayAskPermission,
  }) async {
    calls++;
    asked = mayAskPermission;
    return Right(
      DeviceFix(
        lat: 35.6595,
        lng: 139.7005,
        accuracyM: 8,
        capturedAt: DateTime.utc(2026, 12, 20, 12),
      ),
    );
  }

  @override
  Stream<DeviceFix> watchFixes({Duration? interval}) => const Stream.empty();
}

class _QuietDeviceLocation implements DeviceLocation {
  @override
  Future<Either<Failure, DeviceFix>> currentFix({
    required bool mayAskPermission,
  }) async =>
      const Left(LocationFixUnavailableFailure());

  @override
  Stream<DeviceFix> watchFixes({Duration? interval}) => const Stream.empty();
}

class _QuietLiveService implements LiveLocationForegroundService {
  @override
  Future<void> start({required String title, required String body}) async {}

  @override
  Future<void> showStopped({
    required String title,
    required String body,
  }) async {}

  @override
  Future<void> stop() async {}

  @override
  void listenForStop(
    void Function() onStop, {
    void Function()? onStartFailed,
    void Function()? onNotificationsBlocked,
  }) {}
}
