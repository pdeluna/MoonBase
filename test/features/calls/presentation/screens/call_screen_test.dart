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
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/screens/call_screen.dart';
import 'package:moonbase_skeleton/features/calls/presentation/video/call_video_views.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/call_start_button.dart';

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

const _unnamed = CallParticipant(
  userId: UserId('cara'),
  displayName: '',
  isLocal: false,
  isSpeaking: false,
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
      if (userId == 'cara') {
        return const MemberPresentation(
          nickname: 'Cara Lovelace',
          nameColor: Color(0xFF6A1B9A),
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
    expect(find.byTooltip('Mute'), findsNothing);
    expect(find.byTooltip('Speaker off'), findsNothing);
    expect(find.byKey(const Key('call-ring')), findsNothing);
    expect(find.byTooltip('Leave'), findsOneWidget);

    harness.media.emit(const CallSessionSnapshot(
      state: CallSessionState.connecting,
      callId: CallId('call-1'),
    ));
    await tester.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.byTooltip('Mute'), findsNothing);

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
    expect(find.byTooltip('Mute'), findsOneWidget);
    expect(find.byTooltip('Speaker off'), findsOneWidget);
    expect(find.byKey(const Key('call-ring')), findsOneWidget);
    expect(router.state.uri.path, callLocation(harness.scope.id));

    harness.media.emit(const CallSessionSnapshot(
      state: CallSessionState.reconnecting,
      callId: CallId('call-1'),
    ));
    await tester.pump();
    expect(find.text('Reconnecting…'), findsOneWidget);
    expect(find.byTooltip('Mute'), findsOneWidget);
    expect(find.byTooltip('Speaker off'), findsOneWidget);
    expect(find.byKey(const Key('call-ring')), findsOneWidget);
  });

  testWidgets('CallBusyFailure pops the screen', (tester) async {
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('other-base-call'),
    );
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
            body: const Text('chat-home'),
          ),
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

    await tester.tap(find.byTooltip('Call'));
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/chat');
    expect(find.text('chat-home'), findsOneWidget);
    expect(find.text('Connecting…'), findsNothing);
    expect(
      harness.controller!.state.lastFailure?.failure,
      isA<CallBusyFailure>(),
    );
    expect(harness.controller!.state.isJoining, isFalse);
    verifyNever(() => harness.join(any()));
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
    expect(find.byTooltip('Mute'), findsOneWidget);
    expect(harness.controller!.state.session, CallSessionState.connected);

    await tester.tap(find.byTooltip('Leave'));
    await tester.pumpAndSettle();

    verify(() => harness.leave(any())).called(1);
    expect(router.state.uri.path, '/chat');
    expect(find.text('chat-home'), findsOneWidget);
    expect(find.byTooltip('Leave'), findsNothing);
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

  testWidgets('participants use the call name, then the profile name',
      (tester) async {
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [_local, _remote, _unnamed];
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

    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Ada Lovelace'), findsNothing);
    expect(find.text('(you)'), findsOneWidget);
    expect(find.text('Grace'), findsOneWidget);
    expect(find.text('User bob-bob-...'), findsNothing);
    expect(find.text('Cara Lovelace'), findsOneWidget);
    expect(find.byIcon(Icons.mic_off), findsOneWidget);
    expect(find.byIcon(Icons.graphic_eq), findsOneWidget);

    final name = tester.widget<Text>(find.text('Ada'));
    expect(name.style?.color, const Color(0xFF1565C0));
    final fallback = tester.widget<Text>(find.text('Cara Lovelace'));
    expect(fallback.style?.color, const Color(0xFF6A1B9A));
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

    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('Camera switch is shown when connected and taps enable it',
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
    final router = await pumpShell(tester);
    await openCall(tester, router);

    expect(find.byKey(const Key('call-camera')), findsOneWidget);
    await tester.tap(find.byKey(const Key('call-camera')));
    await tester.pump();

    expect(harness.media.cameraCalls, [true]);
  });

  testWidgets('video views show for camera-on tiles and avatars otherwise',
      (tester) async {
    const callId = CallId('call-1');
    const localOn = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: true,
      isCameraOn: true,
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [localOn, _remote];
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
        overrides: [
          ...harness.overrides,
          callVideoViewsProvider.overrideWithValue(const _KeyedVideoViews()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await openCall(tester, router);

    expect(find.byKey(const Key('video-alice')), findsOneWidget);
    expect(find.byKey(const Key('video-bob-bob-bob')), findsNothing);
    expect(find.text('G'), findsOneWidget);
  });

  testWidgets('flip appears in the control bar only while the camera is on',
      (tester) async {
    const callId = CallId('call-1');
    const localOn = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: true,
      isCameraOn: true,
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [localOn, _remote];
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

    expect(find.byTooltip('Flip camera'), findsOneWidget);
    await tester.tap(find.byTooltip('Flip camera'));
    await tester.pump();
    expect(harness.media.switchCalls, 1);

    harness.media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: callId,
      ),
      participants: const [_local, _remote],
    );
    await tester.pump();
    expect(find.byTooltip('Flip camera'), findsNothing);
  });

  testWidgets('voice layout keeps the tile grid and hides the view toggle',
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

    expect(find.byKey(const Key('call-view-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('alice')), findsOneWidget);
    expect(find.byKey(const ValueKey('bob-bob-bob')), findsOneWidget);
    expect(find.byKey(const ValueKey('stage-alice')), findsNothing);
  });

  testWidgets('stage view shows stage and strip; strip tap swaps the stage',
      (tester) async {
    const callId = CallId('call-1');
    const localOn = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: true,
      isCameraOn: true,
    );
    const remoteOn = CallParticipant(
      userId: UserId('bob-bob-bob'),
      displayName: 'Grace',
      isLocal: false,
      isSpeaking: true,
      isMuted: false,
      isCameraOn: true,
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [localOn, remoteOn, _unnamed];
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

    expect(find.byKey(const ValueKey('stage-bob-bob-bob')), findsOneWidget);
    expect(find.byKey(const ValueKey('strip-alice')), findsOneWidget);
    expect(find.byKey(const ValueKey('strip-audio-cara')), findsOneWidget);
    expect(find.byKey(const ValueKey('strip-cara')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('strip-alice')));
    await tester.pump();

    expect(find.byKey(const ValueKey('stage-alice')), findsOneWidget);
    expect(find.byKey(const ValueKey('strip-bob-bob-bob')), findsOneWidget);
  });

  testWidgets('view toggle switches stage ↔ grid with matching icon and tooltip',
      (tester) async {
    const callId = CallId('call-1');
    const localOn = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: true,
      isCameraOn: true,
    );
    const remoteOn = CallParticipant(
      userId: UserId('bob-bob-bob'),
      displayName: 'Grace',
      isLocal: false,
      isSpeaking: false,
      isMuted: false,
      isCameraOn: true,
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [localOn, remoteOn];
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

    expect(find.byTooltip('Grid view'), findsOneWidget);
    expect(find.byIcon(Icons.grid_view), findsOneWidget);
    expect(find.byKey(const ValueKey('stage-bob-bob-bob')), findsOneWidget);

    await tester.tap(find.byKey(const Key('call-view-toggle')));
    await tester.pump();

    expect(find.byTooltip('Stage view'), findsOneWidget);
    expect(find.byIcon(Icons.view_agenda), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-alice')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-bob-bob-bob')), findsOneWidget);
    expect(find.byKey(const ValueKey('stage-bob-bob-bob')), findsNothing);

    await tester.tap(find.byKey(const Key('call-view-toggle')));
    await tester.pump();

    expect(find.byTooltip('Grid view'), findsOneWidget);
    expect(find.byKey(const ValueKey('stage-bob-bob-bob')), findsOneWidget);
  });

  testWidgets('grid view shows only camera-on tiles; audio stays in the row',
      (tester) async {
    const callId = CallId('call-1');
    const localOn = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: true,
      isCameraOn: true,
    );
    const remoteOn = CallParticipant(
      userId: UserId('bob-bob-bob'),
      displayName: 'Grace',
      isLocal: false,
      isSpeaking: false,
      isMuted: false,
      isCameraOn: true,
    );
    const caraOn = CallParticipant(
      userId: UserId('cara'),
      displayName: 'Cara',
      isLocal: false,
      isSpeaking: false,
      isMuted: false,
      isCameraOn: true,
    );
    const dan = CallParticipant(
      userId: UserId('dan'),
      displayName: 'Dan',
      isLocal: false,
      isSpeaking: false,
      isMuted: false,
    );
    const beaOn = CallParticipant(
      userId: UserId('bea'),
      displayName: 'Bea',
      isLocal: false,
      isSpeaking: false,
      isMuted: false,
      isCameraOn: true,
    );

    Future<void> openWith(List<CallParticipant> people) async {
      harness.media.current = const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: callId,
      );
      harness.media.currentParticipants = people;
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
      await tester.tap(find.byKey(const Key('call-view-toggle')));
      await tester.pump();
    }

    await openWith(const [localOn, dan]);
    expect(find.byKey(const ValueKey('grid-alice')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-audio-dan')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-dan')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await harness.close();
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

    await openWith(const [localOn, remoteOn]);
    expect(find.byKey(const ValueKey('grid-alice')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-bob-bob-bob')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await harness.close();
    harness = CallWidgetHarness();
    harness.present = (_) => const MemberPresentation(
          nickname: 'Ada Lovelace',
          nameColor: Color(0xFF1565C0),
        );

    await openWith(const [localOn, remoteOn, caraOn, beaOn, dan]);
    expect(find.byKey(const ValueKey('grid-alice')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-bob-bob-bob')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-cara')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-bea')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-audio-dan')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-dan')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('grid-cara')));
    await tester.pump();
    expect(find.byKey(const ValueKey('stage-cara')), findsOneWidget);
    expect(find.byTooltip('Grid view'), findsOneWidget);
  });

  testWidgets('stage, strip and grid all pass cover fit', (tester) async {
    const callId = CallId('call-1');
    const localOn = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: true,
      isCameraOn: true,
    );
    const remoteOn = CallParticipant(
      userId: UserId('bob-bob-bob'),
      displayName: 'Grace',
      isLocal: false,
      isSpeaking: false,
      isMuted: false,
      isCameraOn: true,
    );
    final recorder = _RecordingVideoViews();
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [localOn, remoteOn];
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
        overrides: [
          ...harness.overrides,
          callVideoViewsProvider.overrideWithValue(recorder),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await openCall(tester, router);

    expect(recorder.fitsFor('bob-bob-bob'), everyElement(CallVideoFit.cover));
    expect(recorder.fitsFor('alice'), everyElement(CallVideoFit.cover));

    recorder.calls.clear();
    await tester.tap(find.byKey(const Key('call-view-toggle')));
    await tester.pump();

    expect(recorder.fitsFor('alice'), everyElement(CallVideoFit.cover));
    expect(recorder.fitsFor('bob-bob-bob'), everyElement(CallVideoFit.cover));
  });

  testWidgets('stage tile fills the screen edge to edge', (tester) async {
    const callId = CallId('call-1');
    const localOn = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: true,
      isCameraOn: true,
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [localOn];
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

    final stageSize =
        tester.getSize(find.byKey(const ValueKey('stage-alice')));
    final callScaffold = find.byWidgetPredicate(
      (widget) => widget is Scaffold && widget.appBar != null,
    );
    expect(stageSize, tester.getSize(callScaffold));
  });

  testWidgets('stage app bar is transparent and body extends behind it',
      (tester) async {
    const callId = CallId('call-1');
    const localOn = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: true,
      isCameraOn: true,
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [localOn, _remote];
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

    Scaffold callScaffold() {
      return tester
          .widgetList<Scaffold>(find.byType(Scaffold))
          .firstWhere((scaffold) => scaffold.appBar != null);
    }

    var scaffold = callScaffold();
    var appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(scaffold.extendBodyBehindAppBar, isTrue);
    expect(appBar.backgroundColor, Colors.transparent);
    expect(appBar.forceMaterialTransparency, isTrue);

    await tester.tap(find.byKey(const Key('call-view-toggle')));
    await tester.pump();
    scaffold = callScaffold();
    appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(scaffold.extendBodyBehindAppBar, isFalse);
    expect(appBar.forceMaterialTransparency, isFalse);

    harness.media.emit(
      const CallSessionSnapshot(
        state: CallSessionState.connected,
        callId: callId,
      ),
      participants: const [_local, _remote],
    );
    await tester.pump();
    scaffold = callScaffold();
    expect(scaffold.extendBodyBehindAppBar, isFalse);
  });

  testWidgets('tapping the stage toggles overlays; grid switch resets them',
      (tester) async {
    const callId = CallId('call-1');
    const localOn = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: true,
      isCameraOn: true,
    );
    const remoteOn = CallParticipant(
      userId: UserId('bob-bob-bob'),
      displayName: 'Grace',
      isLocal: false,
      isSpeaking: false,
      isMuted: false,
      isCameraOn: true,
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [localOn, remoteOn];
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

    expect(find.byTooltip('Leave').hitTestable(), findsOneWidget);
    expect(
      find.byKey(const ValueKey('strip-alice')).hitTestable(),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('stage-name-chip')).hitTestable(),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('stage-bob-bob-bob')));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Leave').hitTestable(), findsNothing);
    expect(
      find.byKey(const ValueKey('strip-alice')).hitTestable(),
      findsNothing,
    );
    expect(
      find.byKey(const Key('stage-name-chip')).hitTestable(),
      findsNothing,
    );
    expect(find.byKey(const Key('call-view-toggle')).hitTestable(), findsOneWidget);
    expect(find.byType(BackButton).hitTestable(), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stage-bob-bob-bob')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Leave').hitTestable(), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stage-bob-bob-bob')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Leave').hitTestable(), findsNothing);

    await tester.tap(find.byKey(const Key('call-view-toggle')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('call-view-toggle')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Leave').hitTestable(), findsOneWidget);
    expect(
      find.byKey(const Key('stage-name-chip')).hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('stage shows the avatar placeholder while the track is missing',
      (tester) async {
    const callId = CallId('call-1');
    const remoteOn = CallParticipant(
      userId: UserId('bob-bob-bob'),
      displayName: 'Grace',
      isLocal: false,
      isSpeaking: false,
      isMuted: false,
      isCameraOn: true,
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [_local, remoteOn];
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
        overrides: [
          ...harness.overrides,
          callVideoViewsProvider.overrideWithValue(
            const _PlaceholderReturningVideoViews(),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await openCall(tester, router);

    final stage = find.byKey(const ValueKey('stage-bob-bob-bob'));
    expect(stage, findsOneWidget);
    expect(find.descendant(of: stage, matching: find.text('G')), findsOneWidget);
  });

  testWidgets('stage name chip shows name and mute/speaking icons',
      (tester) async {
    const callId = CallId('call-1');
    const remoteOn = CallParticipant(
      userId: UserId('bob-bob-bob'),
      displayName: 'Grace',
      isLocal: false,
      isSpeaking: true,
      isMuted: true,
      isCameraOn: true,
    );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [_local, remoteOn];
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

    final chip = find.byKey(const Key('stage-name-chip'));
    expect(chip, findsOneWidget);
    expect(find.descendant(of: chip, matching: find.text('Grace')), findsOneWidget);
    expect(
      find.descendant(of: chip, matching: find.byIcon(Icons.mic_off)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: chip, matching: find.byIcon(Icons.graphic_eq)),
      findsOneWidget,
    );
    // Stage fill has no full-width name bar — only the chip names the stage.
    final stage = find.byKey(const ValueKey('stage-bob-bob-bob'));
    expect(find.descendant(of: stage, matching: find.text('Grace')), findsNothing);
  });

  testWidgets('control bar mic, speaker, camera, flip, ring and leave',
      (tester) async {
    const callId = CallId('call-1');
    const localOn = CallParticipant(
      userId: UserId('alice'),
      displayName: 'Ada',
      isLocal: true,
      isSpeaking: false,
      isMuted: false,
      isCameraOn: true,
    );
    when(() => harness.mute(any())).thenAnswer(
      (_) async => const Right(Unit.instance),
    );
    when(() => harness.speaker(any())).thenAnswer(
      (_) async => const Right(Unit.instance),
    );
    when(() => harness.leave(any())).thenAnswer((_) async {
      harness.media
          .emit(const CallSessionSnapshot(state: CallSessionState.ended));
      return const Right(Unit.instance);
    });
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [localOn];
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

    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();
    verify(() => harness.mute(any())).called(1);

    await tester.tap(find.byTooltip('Speaker off'));
    await tester.pump();
    verify(() => harness.speaker(any())).called(1);

    expect(find.byKey(const Key('call-camera')), findsOneWidget);
    await tester.tap(find.byKey(const Key('call-camera')));
    await tester.pump();
    expect(harness.media.cameraCalls, [false]);

    expect(find.byTooltip('Flip camera'), findsOneWidget);
    expect(find.byKey(const Key('call-ring')), findsOneWidget);

    await tester.tap(find.byTooltip('Leave'));
    await tester.pumpAndSettle();
    verify(() => harness.leave(any())).called(1);
  });

  testWidgets('camera button is disabled while isCameraChanging', (tester) async {
    const callId = CallId('call-1');
    final gate = Completer<void>();
    harness.media.cameraHold = gate;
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
    final router = await pumpShell(tester);
    await openCall(tester, router);

    await tester.tap(find.byKey(const Key('call-camera')));
    await tester.pump();

    final button = tester.widget<IconButton>(
      find.byKey(const Key('call-camera')),
    );
    expect(button.onPressed, isNull);
    expect(harness.controller!.state.isCameraChanging, isTrue);

    gate.complete();
    await tester.pump();
    await tester.pump();
  });
}

class _KeyedVideoViews implements CallVideoViews {
  const _KeyedVideoViews();

  @override
  Widget participantVideo(
    UserId id, {
    required CallVideoSource source,
    required bool isLocal,
    required Widget placeholder,
    CallVideoFit fit = CallVideoFit.cover,
  }) =>
      Container(key: Key('video-${id.value}'));
}

class _RecordingVideoViews implements CallVideoViews {
  final calls = <({UserId id, CallVideoFit fit})>[];

  List<CallVideoFit> fitsFor(String id) => [
        for (final call in calls)
          if (call.id.value == id) call.fit,
      ];

  @override
  Widget participantVideo(
    UserId id, {
    required CallVideoSource source,
    required bool isLocal,
    required Widget placeholder,
    CallVideoFit fit = CallVideoFit.cover,
  }) {
    calls.add((id: id, fit: fit));
    return Container(key: Key('video-${id.value}'));
  }
}

/// Mimics a subscribed participant whose track has not arrived yet.
class _PlaceholderReturningVideoViews implements CallVideoViews {
  const _PlaceholderReturningVideoViews();

  @override
  Widget participantVideo(
    UserId id, {
    required CallVideoSource source,
    required bool isLocal,
    required Widget placeholder,
    CallVideoFit fit = CallVideoFit.cover,
  }) =>
      placeholder;
}
