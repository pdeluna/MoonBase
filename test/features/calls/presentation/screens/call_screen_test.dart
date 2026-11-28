import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_route.dart';
import 'package:moonbase_skeleton/features/calls/presentation/screens/call_screen.dart';

import '../call_widget_harness.dart';

const _local = CallParticipant(
  userId: UserId('alice'),
  displayName: 'Ada',
  isLocal: true,
  isSpeaking: false,
  isMuted: true,
);

const _remote = CallParticipant(
  userId: UserId('bob-bob-bob'),
  displayName: 'Grace',
  isLocal: false,
  isSpeaking: true,
  isMuted: false,
);

void main() {
  setUpAll(registerCallWidgetFallbacks);

  late CallWidgetHarness harness;

  setUp(() {
    harness = CallWidgetHarness();
    harness.present = (userId) {
      if (userId == 'bob-bob-bob') {
        return const MemberPresentation(
          nickname: 'User bob-bob-...',
          nameColor: Color(0xFF2E7D32),
        );
      }
      return const MemberPresentation(
        nickname: 'Ada Lovelace',
        nameColor: Color(0xFF1565C0),
      );
    };
  });

  tearDown(() => harness.close());

  Future<GoRouter> pumpShell(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/chat',
      routes: [
        GoRoute(
          path: '/chat',
          builder: (_, __) => const Scaffold(body: Text('chat-home')),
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
        overrides: harness.overrides,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    return router;
  }

  Future<void> openCall(WidgetTester tester, GoRouter router) async {
    router.push(callLocation(harness.scope.id));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets('controls stay hidden until connected or reconnecting',
      (tester) async {
    final gate = Completer<Either<Failure, CallTicket>>();
    when(() => harness.join(any())).thenAnswer((_) => gate.future);
    harness.start();
    final router = await pumpShell(tester);
    final pending = harness.controller!.join();
    await openCall(tester, router);

    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.text('Mute'), findsNothing);
    expect(find.text('Speaker'), findsNothing);
    expect(find.text('Leave'), findsOneWidget);

    harness.media.emit(const CallSessionSnapshot(
      state: CallSessionState.connecting,
      callId: CallId('call-1'),
    ));
    await tester.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.text('Mute'), findsNothing);

    harness.media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: CallId('call-1'),
      ),
      participants: const [_local, _remote],
    );
    gate.complete(const Right(
      CallTicket(callId: 'call-1', url: 'wss://example', token: 't'),
    ));
    await pending;
    await tester.pump();

    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Mute'), findsOneWidget);
    expect(find.text('Speaker'), findsOneWidget);
    expect(router.state.uri.path, callLocation(harness.scope.id));

    harness.media.emit(const CallSessionSnapshot(
      state: CallSessionState.reconnecting,
      callId: CallId('call-1'),
    ));
    await tester.pump();
    expect(find.text('Reconnecting…'), findsOneWidget);
    expect(find.text('Mute'), findsOneWidget);
    expect(find.text('Speaker'), findsOneWidget);
  });

  testWidgets('a failed callable pops the screen', (tester) async {
    final gate = Completer<Either<Failure, CallTicket>>();
    when(() => harness.join(any())).thenAnswer((_) => gate.future);
    harness.start();
    final router = await pumpShell(tester);
    final pending = harness.controller!.join();
    await openCall(tester, router);
    expect(find.text('Connecting…'), findsOneWidget);

    gate.complete(const Left(CallConnectFailure()));
    await pending;
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/chat');
    expect(find.text('chat-home'), findsOneWidget);
    expect(find.text('Connecting…'), findsNothing);
    verifyNever(() => harness.leave(any()));
  });

  testWidgets('Open while connected then Leave pops the screen',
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
    final router = await pumpShell(tester);
    await openCall(tester, router);

    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Mute'), findsOneWidget);
    expect(harness.controller!.state.session, CallSessionState.connected);

    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();

    verify(() => harness.leave(any())).called(1);
    expect(router.state.uri.path, '/chat');
    expect(find.text('chat-home'), findsOneWidget);
    expect(find.text('Leave'), findsNothing);
    expect(find.text('Connected'), findsNothing);
  });

  testWidgets('back leaves the call running', (tester) async {
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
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
    final router = await pumpShell(tester);
    await openCall(tester, router);
    expect(find.text('Connected'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    verifyNever(() => harness.leave(any()));
    expect(harness.controller!.state.session, CallSessionState.connected);
    expect(router.state.uri.path, '/chat');
    expect(find.text('chat-home'), findsOneWidget);
    expect(find.text('Connected'), findsNothing);
  });

  testWidgets('participants use the profile name, colour, and indicators',
      (tester) async {
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [_local, _remote];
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
    final router = await pumpShell(tester);
    await openCall(tester, router);

    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('(you)'), findsOneWidget);
    expect(find.text('Grace'), findsOneWidget);
    expect(find.text('User bob-bob-...'), findsNothing);
    expect(find.byIcon(Icons.mic_off), findsOneWidget);
    expect(find.byIcon(Icons.graphic_eq), findsOneWidget);

    final name = tester.widget<Text>(find.text('Ada Lovelace'));
    expect(name.style?.color, const Color(0xFF1565C0));
  });

  testWidgets('the call screen does not snackbar a failure', (tester) async {
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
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
    when(() => harness.mute(any())).thenAnswer(
      (_) async => const Left(MicrophonePermissionFailure()),
    );
    harness.start();
    final router = await pumpShell(tester);
    await openCall(tester, router);

    await tester.tap(find.text('Mute'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Connected'), findsOneWidget);
  });
}
