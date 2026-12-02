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

  testWidgets('the accept path reads the claim before leaving the old call',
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
        presenter.order.take(2).toList(), <String>['readLockedCall', 'leave']);
    expect(
      container.read(lockedCallModeProvider),
      const LockedCall(baseId: 'base-2', callId: 'new-call'),
    );
    expect(router.state.uri.path, '/call/base-2');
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
