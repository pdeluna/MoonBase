import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_route.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/locked_call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';
import 'package:moonbase_skeleton/features/calls/presentation/screens/call_screen.dart';

import '../call_widget_harness.dart';

const _local = CallParticipant(
  userId: UserId('alice'),
  displayName: 'Ada',
  isLocal: true,
  isSpeaking: false,
  isMuted: false,
);

void main() {
  setUpAll(registerCallWidgetFallbacks);

  late CallWidgetHarness harness;
  late _FakeRingPresenter presenter;

  setUp(() {
    harness = CallWidgetHarness();
    presenter = _FakeRingPresenter();
    harness.present = (_) => const MemberPresentation(
          nickname: 'Ada Lovelace',
          nameColor: Color(0xFF1565C0),
        );
  });

  tearDown(() => harness.close());

  Future<GoRouter> pumpCall(
    WidgetTester tester, {
    required String initialPath,
    LockedCall? claim,
    List<GoRoute> extraRoutes = const <GoRoute>[],
  }) async {
    final GoRouter router = GoRouter(
      initialLocation: initialPath,
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, __) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: callRoutePath,
          builder: (_, state) => CallScreen(
            baseId: state.pathParameters['baseId']!,
          ),
        ),
        ...extraRoutes,
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...harness.overrides,
          ringPresenterProvider.overrideWithValue(presenter),
          lockedCallModeProvider.overrideWith((ref) => claim),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    return router;
  }

  testWidgets('with a claim, Back requests dismiss and stays', (tester) async {
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [_local];
    harness.repo.seed = LiveCallFeed(
      call: Call(
        id: callId,
        scope: harness.scope,
        status: CallStatus.live,
        createdBy: const UserId('alice'),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      fromCache: false,
    );
    harness.start();
    final router = await pumpCall(
      tester,
      initialPath: callLocation(harness.scope.id),
      claim: LockedCall(baseId: harness.scope.id, callId: callId.value),
    );

    expect(find.text('Connected'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(presenter.dismissCalls, 1);
    expect(router.state.uri.path, callLocation(harness.scope.id));
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('Ring is hidden; Mute, Speaker and Leave are shown',
      (tester) async {
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [_local];
    harness.repo.seed = LiveCallFeed(
      call: Call(
        id: callId,
        scope: harness.scope,
        status: CallStatus.live,
        createdBy: const UserId('alice'),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      fromCache: false,
    );
    harness.start();
    await pumpCall(
      tester,
      initialPath: callLocation(harness.scope.id),
      claim: LockedCall(baseId: harness.scope.id, callId: callId.value),
    );

    expect(find.text('Mute'), findsOneWidget);
    expect(find.text('Speaker'), findsOneWidget);
    expect(find.text('Leave'), findsOneWidget);
    expect(find.byKey(const Key('call-ring')), findsNothing);
  });

  testWidgets(
      'with a claim for this base, finishing calls endLockedCall and does not pop',
      (tester) async {
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [_local];
    harness.repo.seed = LiveCallFeed(
      call: Call(
        id: callId,
        scope: harness.scope,
        status: CallStatus.live,
        createdBy: const UserId('alice'),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      fromCache: false,
    );
    when(() => harness.leave(any())).thenAnswer((_) async {
      harness.media
          .emit(const CallSessionSnapshot(state: CallSessionState.ended));
      return const Right(Unit.instance);
    });
    harness.start();
    final router = await pumpCall(
      tester,
      initialPath: callLocation(harness.scope.id),
      claim: LockedCall(baseId: harness.scope.id, callId: callId.value),
    );

    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();

    expect(presenter.endCalls, 1);
    expect(router.state.uri.path, callLocation(harness.scope.id));
    expect(find.text('Leave'), findsOneWidget);
  });

  testWidgets(
      'with a claim for base B, base A finishing does not call endLockedCall',
      (tester) async {
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [_local];
    harness.repo.seed = LiveCallFeed(
      call: Call(
        id: callId,
        scope: harness.scope,
        status: CallStatus.live,
        createdBy: const UserId('alice'),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      fromCache: false,
    );
    when(() => harness.leave(any())).thenAnswer((_) async {
      harness.media
          .emit(const CallSessionSnapshot(state: CallSessionState.ended));
      return const Right(Unit.instance);
    });
    harness.start();
    final router = await pumpCall(
      tester,
      initialPath: callLocation(harness.scope.id),
      claim: const LockedCall(baseId: 'base-b', callId: 'other-call'),
    );

    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();

    expect(presenter.endCalls, 0);
    expect(router.state.uri.path, callLocation(harness.scope.id));
  });

  testWidgets('with no claim and an empty stack, Back goes /home',
      (tester) async {
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [_local];
    harness.repo.seed = LiveCallFeed(
      call: Call(
        id: callId,
        scope: harness.scope,
        status: CallStatus.live,
        createdBy: const UserId('alice'),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      fromCache: false,
    );
    harness.start();
    final router = await pumpCall(
      tester,
      initialPath: callLocation(harness.scope.id),
    );

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(presenter.dismissCalls, 0);
    expect(router.state.uri.path, '/home');
    expect(find.text('home'), findsOneWidget);
  });
}

class _FakeRingPresenter implements RingPresenter {
  int dismissCalls = 0;
  int endCalls = 0;
  LockedCall? claim;

  @override
  Future<LockedCall?> readLockedCall() async => claim;

  @override
  Future<void> endLockedCall() async {
    endCalls += 1;
    claim = null;
  }

  @override
  Future<void> requestDismissKeyguard() async {
    dismissCalls += 1;
  }

  @override
  Stream<LockedCall?> get lockedCallChanges =>
      const Stream<LockedCall?>.empty();

  @override
  Future<void> setAnswerWithoutUnlocking(bool enabled) async {}

  @override
  Future<void> setAppearance(RingAppearance appearance) async {}

  @override
  Future<void> show(RingPayload ring) async {}

  @override
  Future<ShownRing?> current(String baseId, String callId) async => null;

  @override
  Future<void> cancel(RingCancelPayload cancel) async {}

  @override
  Future<void> showMissed({
    required String baseId,
    required String callId,
    required String callerName,
  }) async {}

  @override
  Future<PendingRingAccept?> readAndClearPendingAccept() async => null;

  @override
  Future<String?> readAndClearPendingBaseOpen() async => null;

  @override
  Stream<void> get pendingChanges => const Stream<void>.empty();
}
