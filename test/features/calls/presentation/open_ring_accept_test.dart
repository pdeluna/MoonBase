import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/call_notification_binding.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/join_call.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_route.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/locked_call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';
import 'package:moonbase_skeleton/features/calls/presentation/screens/call_screen.dart';
import 'package:moonbase_skeleton/router.dart';

import 'call_widget_harness.dart';

void main() {
  setUpAll(registerCallWidgetFallbacks);

  testWidgets(
      'a locked claim for this base goes to the call before leaving the old call',
      (tester) async {
    final CallWidgetHarness harness = CallWidgetHarness();
    addTearDown(harness.close);
    final _OrderPresenter presenter = _OrderPresenter(
      claim: const LockedCall(baseId: 'base-2', callId: 'new-call'),
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('old-call'),
    );
    when(() => harness.leave(any())).thenAnswer((_) async {
      presenter.record('leave');
      harness.media
          .emit(const CallSessionSnapshot(state: CallSessionState.idle));
      return const Right(Unit.instance);
    });
    when(() => harness.join(any())).thenAnswer((invocation) async {
      presenter.record('join');
      final JoinCallParams params =
          invocation.positionalArguments.first as JoinCallParams;
      return Right(
        CallTicket(
          callId: params.callId?.value ?? 'new-call',
          url: 'wss://example',
          token: 't',
        ),
      );
    });
    harness.start();

    final GoRouter router = GoRouter(
      initialLocation: '/home',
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
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...harness.overrides,
          ringPresenterProvider.overrideWithValue(presenter),
          leaveCallUseCaseProvider.overrideWithValue(harness.leave),
          callMediaSessionProvider.overrideWithValue(harness.media),
          routerProvider.overrideWithValue(router),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await openAndJoinRingAccept(
      container,
      PendingRingAccept(
        baseId: 'base-2',
        callId: 'new-call',
        expiresAtMs: DateTime.now().millisecondsSinceEpoch + 60000,
        acceptedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      presenter.order.take(2).toList(),
      <String>['readLockedCall', 'leave'],
    );
    expect(
      container.read(lockedCallModeProvider),
      const LockedCall(baseId: 'base-2', callId: 'new-call'),
    );
    expect(router.state.uri.path, '/call/base-2');
  });

  testWidgets('with no claim, home mounts before join and the call is pushed',
      (tester) async {
    final CallWidgetHarness harness = CallWidgetHarness(baseId: 'base-2');
    addTearDown(harness.close);
    final _OrderPresenter presenter = _OrderPresenter(claim: null);
    final Completer<Either<Failure, CallTicket>> gate =
        Completer<Either<Failure, CallTicket>>();
    harness.media.current =
        const CallSessionSnapshot(state: CallSessionState.idle);
    when(() => harness.join(any())).thenAnswer((invocation) async {
      presenter.record('join');
      return gate.future;
    });
    harness.start();

    final GoRouter router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, __) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: '/profile',
          builder: (_, __) => const Scaffold(body: Text('profile')),
        ),
        GoRoute(
          path: callRoutePath,
          builder: (_, state) => CallScreen(
            baseId: state.pathParameters['baseId']!,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...harness.overrides,
          ringPresenterProvider.overrideWithValue(presenter),
          leaveCallUseCaseProvider.overrideWithValue(harness.leave),
          callMediaSessionProvider.overrideWithValue(harness.media),
          routerProvider.overrideWithValue(router),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    expect(router.state.uri.path, '/profile');

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await openAndJoinRingAccept(
      container,
      PendingRingAccept(
        baseId: 'base-2',
        callId: 'new-call',
        expiresAtMs: DateTime.now().millisecondsSinceEpoch + 60000,
        acceptedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    expect(router.state.uri.path, '/home');
    expect(presenter.order, <String>['readLockedCall']);

    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(presenter.order, <String>['readLockedCall', 'join']);
    expect(router.state.uri.path, '/call/base-2');
    expect(container.read(lockedCallModeProvider), isNull);

    gate.complete(
      const Right(
        CallTicket(callId: 'new-call', url: 'wss://example', token: 't'),
      ),
    );
    await tester.pumpAndSettle();
  });

  testWidgets(
      'a locked accept whose leave fails ends the mode and goes home',
      (tester) async {
    final CallWidgetHarness harness = CallWidgetHarness();
    addTearDown(harness.close);
    final _OrderPresenter presenter = _OrderPresenter(
      claim: const LockedCall(baseId: 'base-2', callId: 'new-call'),
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('old-call'),
    );
    when(() => harness.leave(any())).thenAnswer((_) async {
      presenter.record('leave');
      return const Left(NetworkFailure('offline'));
    });
    when(() => harness.join(any())).thenAnswer((_) async {
      presenter.record('join');
      return const Right(
        CallTicket(callId: 'new-call', url: 'wss://example', token: 't'),
      );
    });
    harness.start();

    final GoRouter router = GoRouter(
      initialLocation: '/home',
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
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...harness.overrides,
          ringPresenterProvider.overrideWithValue(presenter),
          leaveCallUseCaseProvider.overrideWithValue(harness.leave),
          callMediaSessionProvider.overrideWithValue(harness.media),
          routerProvider.overrideWithValue(router),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await openAndJoinRingAccept(
      container,
      PendingRingAccept(
        baseId: 'base-2',
        callId: 'new-call',
        expiresAtMs: DateTime.now().millisecondsSinceEpoch + 60000,
        acceptedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await tester.pumpAndSettle();

    expect(presenter.order, contains('endLockedCall'));
    expect(presenter.order, isNot(contains('join')));
    expect(container.read(lockedCallModeProvider), isNull);
    expect(router.state.uri.path, '/home');
  });

  testWidgets(
      'an unlocked accept whose leave fails does not push the call route',
      (tester) async {
    final CallWidgetHarness harness = CallWidgetHarness(baseId: 'base-2');
    addTearDown(harness.close);
    final _OrderPresenter presenter = _OrderPresenter(claim: null);
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('old-call'),
    );
    when(() => harness.leave(any())).thenAnswer((_) async {
      presenter.record('leave');
      return const Left(NetworkFailure('offline'));
    });
    when(() => harness.join(any())).thenAnswer((_) async {
      presenter.record('join');
      return const Right(
        CallTicket(callId: 'new-call', url: 'wss://example', token: 't'),
      );
    });
    harness.start();

    final GoRouter router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, __) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: '/profile',
          builder: (_, __) => const Scaffold(body: Text('profile')),
        ),
        GoRoute(
          path: callRoutePath,
          builder: (_, state) => CallScreen(
            baseId: state.pathParameters['baseId']!,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...harness.overrides,
          ringPresenterProvider.overrideWithValue(presenter),
          leaveCallUseCaseProvider.overrideWithValue(harness.leave),
          callMediaSessionProvider.overrideWithValue(harness.media),
          routerProvider.overrideWithValue(router),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await openAndJoinRingAccept(
      container,
      PendingRingAccept(
        baseId: 'base-2',
        callId: 'new-call',
        expiresAtMs: DateTime.now().millisecondsSinceEpoch + 60000,
        acceptedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    expect(router.state.uri.path, '/home');
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(presenter.order, <String>['readLockedCall', 'leave']);
    expect(presenter.order, isNot(contains('join')));
    expect(router.state.uri.path, '/home');
  });
}

class _OrderPresenter implements RingPresenter {
  _OrderPresenter({required this.claim});

  LockedCall? claim;
  final List<String> order = <String>[];

  void record(String step) => order.add(step);

  @override
  Future<LockedCall?> readLockedCall() async {
    record('readLockedCall');
    return claim;
  }

  @override
  Future<void> endLockedCall() async {
    record('endLockedCall');
    claim = null;
  }

  @override
  Future<void> requestDismissKeyguard() async {
    record('requestDismissKeyguard');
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
