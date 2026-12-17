import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:moonbase_skeleton/call_notification_binding.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/notifications/domain/decide_notification_open.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/opened_push_message.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/push_message_opens.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/call_notification_opens.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/call_notification_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';
import 'package:moonbase_skeleton/router.dart';

const OpenedPushMessage _familyAsk = OpenedPushMessage(
  data: <String, String>{
    'type': 'location_request',
    'baseId': 'base-family',
  },
);

const OpenedPushMessage _familyCall = OpenedPushMessage(
  data: <String, String>{
    'type': 'call_started',
    'baseId': 'base-family',
    'callId': 'call-1',
  },
);

void main() {
  group('CallNotificationOpens', () {
    test('initial and later taps deliver the base id', () async {
      final _FakeOpens messages = _FakeOpens(
        initial: Future<OpenedPushMessage?>.value(_familyCall),
      );
      final List<String> opened = <String>[];
      final CallNotificationOpens opens = CallNotificationOpens(
        messages: messages,
        onOpened: (OpenedNotification open) => opened.add(open.baseId),
      );
      final StreamSubscription<OpenedPushMessage> subscription = opens.listen();
      addTearDown(subscription.cancel);
      addTearDown(messages.close);

      await opens.deliverInitial();
      expect(opened, <String>['base-family']);

      messages.opened.add(
        const OpenedPushMessage(
          data: <String, String>{
            'type': 'call_started',
            'baseId': 'base-work',
          },
        ),
      );
      await pumpEventQueue();
      expect(opened, <String>['base-family', 'base-work']);
    });

    test('other types, a blank base id, and a null initial do nothing',
        () async {
      final _FakeOpens messages = _FakeOpens(
        initial: Future<OpenedPushMessage?>.value(null),
      );
      final List<String> opened = <String>[];
      final CallNotificationOpens opens = CallNotificationOpens(
        messages: messages,
        onOpened: (OpenedNotification open) => opened.add(open.baseId),
      );
      final StreamSubscription<OpenedPushMessage> subscription = opens.listen();
      addTearDown(subscription.cancel);
      addTearDown(messages.close);

      await opens.deliverInitial();
      messages.opened.add(
        const OpenedPushMessage(
          data: <String, String>{
            'type': 'something_else',
            'baseId': 'base-family',
          },
        ),
      );
      messages.opened.add(
        const OpenedPushMessage(
          data: <String, String>{
            'type': 'call_started',
            'baseId': '  ',
          },
        ),
      );
      await pumpEventQueue();
      expect(opened, isEmpty);
    });

    test('a location request is a location open', () async {
      final _FakeOpens messages = _FakeOpens(
        initial: Future<OpenedPushMessage?>.value(
          const OpenedPushMessage(
            data: <String, String>{
              'type': 'location_request',
              'baseId': 'base-family',
            },
          ),
        ),
      );
      final List<OpenedNotification> opened = <OpenedNotification>[];
      final CallNotificationOpens opens = CallNotificationOpens(
        messages: messages,
        onOpened: opened.add,
      );
      final StreamSubscription<OpenedPushMessage> subscription = opens.listen();
      addTearDown(subscription.cancel);
      addTearDown(messages.close);

      await opens.deliverInitial();
      expect(opened, hasLength(1));
      expect(opened.single.baseId, 'base-family');
      expect(opened.single.location, isTrue);
      expect(
        notificationBaseId(
          const OpenedPushMessage(
            data: <String, String>{
              'type': 'location_request',
              'baseId': 'base-family',
            },
          ),
        ),
        'base-family',
      );
    });
  });

  group('decideNotificationOpen', () {
    const String family = 'base-family';

    test('waits while the user or the base list is loading', () {
      expect(
        decideNotificationOpen(
          pendingBaseId: family,
          userLoading: true,
          signedIn: false,
          basesLoading: false,
          basesFailed: false,
          baseIds: const <String>[family],
          currentPath: '/splash',
        ),
        isA<NotificationOpenWait>(),
      );
      expect(
        decideNotificationOpen(
          pendingBaseId: family,
          userLoading: false,
          signedIn: true,
          basesLoading: true,
          basesFailed: false,
          baseIds: const <String>[],
          currentPath: '/splash',
        ),
        isA<NotificationOpenWait>(),
      );
      expect(
        decideNotificationOpen(
          pendingBaseId: null,
          userLoading: false,
          signedIn: true,
          basesLoading: false,
          basesFailed: false,
          baseIds: const <String>[family],
          currentPath: '/home',
        ),
        isA<NotificationOpenWait>(),
      );
    });

    test('ignores signed out, a failed list, and a base that is not in it', () {
      expect(
        decideNotificationOpen(
          pendingBaseId: family,
          userLoading: false,
          signedIn: false,
          basesLoading: true,
          basesFailed: false,
          baseIds: const <String>[],
          currentPath: '/splash',
        ),
        isA<NotificationOpenIgnore>(),
      );
      expect(
        decideNotificationOpen(
          pendingBaseId: family,
          userLoading: false,
          signedIn: true,
          basesLoading: false,
          basesFailed: true,
          baseIds: const <String>[family],
          currentPath: '/home',
        ),
        isA<NotificationOpenIgnore>(),
      );
      expect(
        decideNotificationOpen(
          pendingBaseId: family,
          userLoading: false,
          signedIn: true,
          basesLoading: false,
          basesFailed: false,
          baseIds: const <String>['base-work'],
          currentPath: '/home',
        ),
        isA<NotificationOpenIgnore>(),
      );
      expect(
        decideNotificationOpen(
          pendingBaseId: '   ',
          userLoading: false,
          signedIn: true,
          basesLoading: false,
          basesFailed: false,
          baseIds: const <String>[family],
          currentPath: '/home',
        ),
        isA<NotificationOpenIgnore>(),
      );
    });

    test('selects a listed base and leaves /home in place', () {
      final NotificationOpenAction away = decideNotificationOpen(
        pendingBaseId: ' $family ',
        userLoading: false,
        signedIn: true,
        basesLoading: false,
        basesFailed: false,
        baseIds: const <String>[family],
        currentPath: '/splash',
      );
      expect(away, isA<NotificationOpenSelect>());
      final NotificationOpenSelect selected = away as NotificationOpenSelect;
      expect(selected.baseId, family);
      expect(selected.goHome, isTrue);

      final NotificationOpenAction home = decideNotificationOpen(
        pendingBaseId: family,
        userLoading: false,
        signedIn: true,
        basesLoading: false,
        basesFailed: false,
        baseIds: const <String>[family],
        currentPath: '/home',
      );
      expect((home as NotificationOpenSelect).goHome, isFalse);
    });
  });

  group('call notification binding', () {
    testWidgets('a cold start selects the base and opens chats',
        (WidgetTester tester) async {
      final Completer<OpenedPushMessage?> gate =
          Completer<OpenedPushMessage?>();
      final _Harness harness = await _Harness.pump(
        tester,
        initial: gate.future,
        user: const AsyncData<UserId?>(UserId('bob')),
        bases: <Base>[_family],
      );

      gate.complete(_familyCall);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(harness.container.read(selectedBaseProvider), _family);
      expect(harness.container.read(pendingHomeTabProvider), chatsHomeTab);
      expect(harness.container.read(pendingNotificationBaseIdProvider), isNull);
      expect(harness.router.state.uri.path, '/home');
    });

    testWidgets('a location request opens Location and asks for one refresh',
        (WidgetTester tester) async {
      final _Harness harness = await _Harness.pump(
        tester,
        initial: Future<OpenedPushMessage?>.value(_familyAsk),
        user: const AsyncData<UserId?>(UserId('bob')),
        bases: <Base>[_family],
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(harness.container.read(selectedBaseProvider), _family);
      expect(harness.container.read(pendingHomeTabProvider), locationHomeTab);
      expect(harness.container.read(pendingLocationRefreshProvider),
          'base-family');
      expect(harness.container.read(pendingNotificationBaseIdProvider), isNull);
      expect(harness.router.state.uri.path, '/home');
    });

    testWidgets('waits for the base list before selecting',
        (WidgetTester tester) async {
      final Completer<List<Base>> bases = Completer<List<Base>>();
      final _Harness harness = await _Harness.pump(
        tester,
        initial: Future<OpenedPushMessage?>.value(_familyCall),
        user: const AsyncData<UserId?>(UserId('bob')),
        basesFuture: bases.future,
      );
      await tester.pump();

      expect(harness.container.read(selectedBaseProvider), isNull);
      expect(harness.container.read(pendingNotificationBaseIdProvider),
          'base-family');
      expect(harness.router.state.uri.path, '/splash');

      bases.complete(<Base>[_family]);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(harness.container.read(selectedBaseProvider), _family);
      expect(harness.container.read(pendingHomeTabProvider), chatsHomeTab);
      expect(harness.container.read(pendingNotificationBaseIdProvider), isNull);
      expect(harness.router.state.uri.path, '/home');
    });

    testWidgets('a signed-out user or a missing base opens normally',
        (WidgetTester tester) async {
      final _Harness signedOut = await _Harness.pump(
        tester,
        initial: Future<OpenedPushMessage?>.value(_familyCall),
        user: const AsyncData<UserId?>(null),
        bases: <Base>[_family],
      );
      await tester.pumpAndSettle();

      expect(signedOut.container.read(selectedBaseProvider), isNull);
      expect(signedOut.container.read(pendingHomeTabProvider), isNull);
      expect(
          signedOut.container.read(pendingNotificationBaseIdProvider), isNull);
      expect(signedOut.router.state.uri.path, '/splash');
    });

    testWidgets('a base the user is not in is dropped',
        (WidgetTester tester) async {
      final _Harness harness = await _Harness.pump(
        tester,
        initial: Future<OpenedPushMessage?>.value(_familyCall),
        user: const AsyncData<UserId?>(UserId('bob')),
        bases: <Base>[_base('base-work', 'Work')],
      );
      await tester.pumpAndSettle();

      expect(harness.container.read(selectedBaseProvider), isNull);
      expect(harness.container.read(pendingNotificationBaseIdProvider), isNull);
      expect(harness.router.state.uri.path, '/splash');
    });

    testWidgets('an open from /home selects the base without navigating',
        (WidgetTester tester) async {
      final Completer<OpenedPushMessage?> gate =
          Completer<OpenedPushMessage?>();
      final _Harness harness = await _Harness.pump(
        tester,
        initialLocation: '/home',
        initial: gate.future,
        user: const AsyncData<UserId?>(UserId('bob')),
        bases: <Base>[_family],
      );

      gate.complete(_familyCall);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(harness.container.read(selectedBaseProvider), _family);
      expect(harness.container.read(pendingHomeTabProvider), chatsHomeTab);
      expect(harness.container.read(pendingNotificationBaseIdProvider), isNull);
      expect(harness.router.state.uri.path, '/home');
    });
  });
}

final Base _family = _base('base-family', 'Family');

Base _base(String id, String name) {
  return Base(
    id: BaseId(id),
    name: name,
    ownerUserId: const UserId('ada'),
    createdAt: DateTime.utc(2026, 1, 1),
  );
}

class _FakeOpens implements PushMessageOpens {
  _FakeOpens({required this.initial});

  final Future<OpenedPushMessage?> initial;
  final StreamController<OpenedPushMessage> opened =
      StreamController<OpenedPushMessage>();

  @override
  Future<OpenedPushMessage?> getInitialMessage() => initial;

  @override
  Stream<OpenedPushMessage> get onMessageOpenedApp => opened.stream;

  Future<void> close() => opened.close();
}

class _Harness {
  _Harness(this.container, this.router);

  final ProviderContainer container;
  final GoRouter router;

  static Future<_Harness> pump(
    WidgetTester tester, {
    required Future<OpenedPushMessage?> initial,
    required AsyncValue<UserId?> user,
    List<Base>? bases,
    Future<List<Base>>? basesFuture,
    String initialLocation = '/splash',
  }) async {
    final _FakeOpens messages = _FakeOpens(initial: initial);
    final GoRouter router = GoRouter(
      initialLocation: initialLocation,
      routes: <RouteBase>[
        GoRoute(
          path: '/splash',
          builder: (_, __) => const SizedBox.shrink(),
        ),
        GoRoute(
          path: '/home',
          builder: (_, __) => const SizedBox.shrink(),
        ),
      ],
    );
    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routerProvider.overrideWithValue(router),
          signedInUserIdProvider.overrideWith((ref) => user),
          basesListProvider.overrideWith(
            (ref) => basesFuture ?? Future<List<Base>>.value(bases!),
          ),
          pushMessageOpensProvider.overrideWithValue(messages),
        ],
        child: Consumer(
          builder: (BuildContext context, WidgetRef ref, Widget? child) {
            container = ProviderScope.containerOf(context);
            ref.watch(callNotificationBindingProvider);
            return MaterialApp.router(routerConfig: ref.watch(routerProvider));
          },
        ),
      ),
    );
    addTearDown(messages.close);
    addTearDown(router.dispose);
    return _Harness(container, router);
  }
}
