import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_route.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/call_banner.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/call_start_button.dart';

import '../call_widget_harness.dart';

void main() {
  setUpAll(registerCallWidgetFallbacks);

  late CallWidgetHarness harness;

  setUp(() {
    harness = CallWidgetHarness();
  });

  tearDown(() => harness.close());

  Call liveCall() {
    return Call(
      id: const CallId('call-1'),
      scope: harness.scope,
      status: CallStatus.live,
      createdBy: const UserId('alice'),
      createdAt: DateTime.now().toUtc().subtract(
            const Duration(minutes: 5, seconds: 30),
          ),
    );
  }

  Future<GoRouter> pumpBanner(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/chat',
      routes: [
        GoRoute(
          path: '/chat',
          builder: (_, __) => Scaffold(
            body: CallBanner(scope: harness.scope),
          ),
        ),
        GoRoute(
          path: callRoutePath,
          builder: (_, state) =>
              Text('opened ${state.pathParameters['baseId']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    return router;
  }

  testWidgets('no live call shows nothing', (tester) async {
    harness.start();
    await pumpBanner(tester);
    harness.repo.add(const LiveCallFeed(call: null, fromCache: false));
    await tester.pump();

    expect(find.textContaining('Call in progress'), findsNothing);
    expect(find.textContaining('In call'), findsNothing);
    expect(find.text('Join'), findsNothing);
    expect(find.text('Open'), findsNothing);
  });

  testWidgets('a live call this device has not joined offers Join',
      (tester) async {
    harness.repo.seed = LiveCallFeed(call: liveCall(), fromCache: false);
    harness.start();
    await pumpBanner(tester);

    expect(find.text('Call in progress · started 5 min ago'), findsOneWidget);
    expect(find.text('Join'), findsOneWidget);
    expect(find.text('Open'), findsNothing);
  });

  testWidgets('connecting, connected, and reconnecting show Open',
      (tester) async {
    harness.repo.seed = LiveCallFeed(call: liveCall(), fromCache: false);
    harness.start();
    await pumpBanner(tester);

    const local = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: false,
    );
    harness.media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connecting,
        callId: CallId('call-1'),
      ),
      participants: const [local],
    );
    await tester.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.text('In call · 1 people'), findsNothing);
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Join'), findsNothing);

    harness.media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-1'),
      ),
      participants: const [local],
    );
    await tester.pump();
    expect(find.text('Connecting…'), findsNothing);
    expect(find.text('In call · 1 people'), findsOneWidget);

    harness.media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.reconnecting,
        callId: CallId('call-1'),
      ),
    );
    await tester.pump();
    expect(find.text('Reconnecting…'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('In call · 1 people'), findsNothing);
  });

  testWidgets('a cached live call shows the hint after the delay',
      (tester) async {
    expect(CallBanner.delay, const Duration(milliseconds: 400));
    harness.repo.seed = LiveCallFeed(call: liveCall(), fromCache: true);
    harness.start();
    await pumpBanner(tester);

    expect(find.text(CallBanner.staleCopy), findsNothing);
    await tester.pump(CallBanner.delay);
    expect(find.text('may be out of date'), findsOneWidget);

    harness.repo.add(
      LiveCallFeed(call: liveCall(), fromCache: false),
    );
    await tester.pump();
    expect(find.text('may be out of date'), findsNothing);
  });

  testWidgets(
      'Join calls join once, opens the call route, and stays disabled '
      'while joining', (tester) async {
    harness.repo.seed = LiveCallFeed(call: liveCall(), fromCache: false);
    final gate = Completer<Either<Failure, CallTicket>>();
    when(() => harness.join(any())).thenAnswer((_) => gate.future);
    harness.start();
    final router = await pumpBanner(tester);

    await tester.tap(find.text('Join'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('opened base-1'), findsOneWidget);
    expect(router.state.uri.path, callLocation(harness.scope.id));
    verify(() => harness.join(any())).called(1);

    router.pop();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Join'))
          .onPressed,
      isNull,
    );

    gate.complete(const Left(CallConnectFailure()));
    await tester.pump();
  });

  testWidgets('Open pushes the call route', (tester) async {
    harness.repo.seed = LiveCallFeed(call: liveCall(), fromCache: false);
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('call-1'),
    );
    harness.start();
    await pumpBanner(tester);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('opened base-1'), findsOneWidget);
  });

  testWidgets(
      'the phone action is disabled while joining and otherwise opens '
      'the call', (tester) async {
    final gate = Completer<Either<Failure, CallTicket>>();
    when(() => harness.join(any())).thenAnswer((_) => gate.future);
    harness.start();
    final router = GoRouter(
      initialLocation: '/chat',
      routes: [
        GoRoute(
          path: '/chat',
          builder: (_, __) => Scaffold(
            appBar: AppBar(
              actions: [CallStartButton(scope: harness.scope)],
            ),
          ),
        ),
        GoRoute(
          path: callRoutePath,
          builder: (_, state) =>
              Text('opened ${state.pathParameters['baseId']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    await tester.tap(find.byTooltip('Call'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('opened base-1'), findsOneWidget);
    verify(() => harness.join(any())).called(1);

    router.pop();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Call'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );

    gate.complete(const Left(CallConnectFailure()));
    await tester.pump();
  });
}
