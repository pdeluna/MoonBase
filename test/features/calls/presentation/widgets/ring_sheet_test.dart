import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base_member.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_status.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_repository.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/cancel_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/ring_everyone.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/ring_member.dart';
import 'package:moonbase_skeleton/features/calls/domain/usecases/watch_rings.dart';
import 'package:moonbase_skeleton/features/calls/presentation/call_route.dart';
import 'package:moonbase_skeleton/features/calls/presentation/controllers/ring_sheet_controller.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_sheet_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/screens/call_screen.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/ring_sheet.dart';

import '../call_widget_harness.dart';

void main() {
  setUpAll(registerCallWidgetFallbacks);

  const scope = RingScope(baseId: BaseId('base-1'), callId: CallId('call-1'));

  testWidgets('Ring opens the sheet for members who are not in the call',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final harness = CallWidgetHarness();
    harness.present = (userId) {
      return MemberPresentation(
        nickname: switch (userId) {
          'ada' => 'Ada',
          'cara' => 'Cara',
          'grace' => 'Grace',
          _ => 'Member $userId',
        },
        nameColor: const Color(0xFF1565C0),
      );
    };
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [
      CallParticipant(
        userId: UserId('ada'),
        displayName: 'Ada',
        isLocal: true,
        isSpeaking: false,
        isMuted: false,
      ),
    ];
    harness.repo.seed = LiveCallFeed(
      call: Call(
        id: callId,
        scope: harness.scope,
        status: CallStatus.live,
        createdBy: const UserId('ada'),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      fromCache: false,
    );
    harness.start();

    final rings = StreamController<List<MemberRing>>.broadcast(sync: true);
    final repo = _Repo(rings);
    final sheet = RingSheetController(
      scope: scope,
      watchRings: WatchRings(repo),
      ringMember: RingMember(repo),
      ringEveryone: RingEveryone(repo),
      cancelRing: CancelRing(repo),
      listMembers: (_) async => Right(<BaseMember>[
        BaseMember(
          userId: const UserId('ada'),
          role: 'member',
          nickname: 'Ada',
          joinedAt: _joined,
        ),
        BaseMember(
          userId: const UserId('grace'),
          role: 'member',
          nickname: 'Grace',
          joinedAt: _joined,
        ),
        BaseMember(
          userId: const UserId('cara'),
          role: 'member',
          nickname: 'Cara',
          joinedAt: _joined,
        ),
      ]),
    );
    addTearDown(() {
      if (sheet.mounted) sheet.dispose();
    });
    addTearDown(rings.close);
    addTearDown(harness.close);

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
          ringSheetControllerProvider.overrideWith((ref, key) => sheet),
          currentUserProvider.overrideWith(
            (ref) => const AsyncData<User?>(
              User(id: UserId('ada'), nickname: 'Ada'),
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    rings.add([
      MemberRing(
        userId: const UserId('grace'),
        status: RingStatus.ringing,
        ringCount: 3,
        expiresAt: DateTime.now().add(const Duration(minutes: 1)),
      ),
    ]);
    router.push(callLocation(harness.scope.id));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byKey(const Key('call-ring')));
    await tester.pumpAndSettle();

    expect(find.text('Ring everyone'), findsOneWidget);
    expect(find.byKey(const Key('ring-row-ada')), findsNothing);
    expect(find.byKey(const Key('ring-row-cara')), findsOneWidget);
    expect(find.byKey(const Key('ring-row-grace')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('ring-row-cara'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('ring-row-grace'))).dy),
    );
    expect(find.byKey(const Key('ring-status-cara')), findsNothing);
    expect(find.text('Ringing'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('ring-action-grace')))
          .child,
      isA<Text>().having((text) => text.data, 'label', 'Cancel'),
    );

    final gate = Completer<Either<Failure, List<RingTargetResult>>>();
    repo.memberResult = gate.future;
    await tester.tap(find.byKey(const Key('ring-action-cara')));
    await tester.pump();
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('ring-everyone')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('ring-action-cara')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('ring-action-grace')))
          .onPressed,
      isNull,
    );

    gate.complete(const Right([
      RingTargetResult(
        userId: UserId('cara'),
        outcome: RingOutcome.ringing,
        devices: 0,
      ),
    ]));
    await tester.pump();
    expect(find.text("Can't ring their phone"), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('ring-everyone')))
          .onPressed,
      isNotNull,
    );

    repo.everyoneResult = const Left(RingAllCooldownFailure());
    await tester.tap(find.byKey(const Key('ring-everyone')));
    await tester.pump();
    expect(find.text('Wait a couple of minutes'), findsOneWidget);
  });

  testWidgets('an idle session closes the ring sheet and the call screen',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final harness = CallWidgetHarness();
    harness.present = (_) => const MemberPresentation(
          nickname: 'Ada',
          nameColor: Color(0xFF1565C0),
        );
    const callId = CallId('call-1');
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: callId,
    );
    harness.media.currentParticipants = const [
      CallParticipant(
        userId: UserId('ada'),
        displayName: 'Ada',
        isLocal: true,
        isSpeaking: false,
        isMuted: false,
      ),
    ];
    harness.repo.seed = LiveCallFeed(
      call: Call(
        id: callId,
        scope: harness.scope,
        status: CallStatus.live,
        createdBy: const UserId('ada'),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      fromCache: false,
    );
    harness.start();

    final rings = StreamController<List<MemberRing>>.broadcast(sync: true);
    final repo = _Repo(rings);
    final sheet = RingSheetController(
      scope: scope,
      watchRings: WatchRings(repo),
      ringMember: RingMember(repo),
      ringEveryone: RingEveryone(repo),
      cancelRing: CancelRing(repo),
      listMembers: (_) async => Right(<BaseMember>[
        BaseMember(
          userId: const UserId('cara'),
          role: 'member',
          nickname: 'Cara',
          joinedAt: _joined,
        ),
      ]),
    );
    addTearDown(() {
      if (sheet.mounted) sheet.dispose();
    });
    addTearDown(rings.close);
    addTearDown(harness.close);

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
          ringSheetControllerProvider.overrideWith((ref, key) => sheet),
          currentUserProvider.overrideWith(
            (ref) => const AsyncData<User?>(
              User(id: UserId('ada'), nickname: 'Ada'),
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    rings.add(const <MemberRing>[]);
    router.push(callLocation(harness.scope.id));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byKey(const Key('call-ring')));
    await tester.pumpAndSettle();

    expect(find.byType(RingSheet, skipOffstage: false), findsOneWidget);
    expect(find.byType(CallScreen, skipOffstage: false), findsOneWidget);

    harness.media.emit(const CallSessionSnapshot(state: CallSessionState.idle));
    await tester.pumpAndSettle();

    expect(find.byType(RingSheet, skipOffstage: false), findsNothing);
    expect(find.byType(CallScreen, skipOffstage: false), findsNothing);
    expect(find.text('Connecting…'), findsNothing);
    expect(find.text('chat-home'), findsOneWidget);
    expect(router.state.uri.path, '/chat');
  });

  testWidgets("nobody to ring says everyone's already here", (tester) async {
    final harness = CallWidgetHarness();
    harness.present = (_) => const MemberPresentation(
          nickname: 'Ada',
          nameColor: Color(0xFF1565C0),
        );
    harness.media.current = const CallSessionSnapshot(
      state: CallSessionState.connected,
      callId: CallId('call-1'),
    );
    harness.start();

    final rings = StreamController<List<MemberRing>>.broadcast(sync: true);
    final repo = _Repo(rings);
    final sheet = RingSheetController(
      scope: scope,
      watchRings: WatchRings(repo),
      ringMember: RingMember(repo),
      ringEveryone: RingEveryone(repo),
      cancelRing: CancelRing(repo),
      listMembers: (_) async => Right(<BaseMember>[
        BaseMember(
          userId: const UserId('ada'),
          role: 'member',
          nickname: 'Ada',
          joinedAt: _joined,
        ),
      ]),
    );
    addTearDown(() {
      if (sheet.mounted) sheet.dispose();
    });
    addTearDown(rings.close);
    addTearDown(harness.close);

    rings.add(const <MemberRing>[]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...harness.overrides,
          ringSheetControllerProvider.overrideWith((ref, key) => sheet),
          currentUserProvider.overrideWith(
            (ref) => const AsyncData<User?>(
              User(id: UserId('ada'), nickname: 'Ada'),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: RingSheet(scope: scope)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("Everyone's already here"), findsOneWidget);
    expect(find.text('Ring everyone'), findsNothing);
    expect(find.byKey(const Key('ring-row-ada')), findsNothing);
  });
}

final _joined = DateTime.utc(2026, 1, 1);

class _Repo implements RingRepository {
  _Repo(this._rings);

  final StreamController<List<MemberRing>> _rings;
  FutureOr<Either<Failure, List<RingTargetResult>>> memberResult =
      const Right(<RingTargetResult>[]);
  FutureOr<Either<Failure, List<RingTargetResult>>> everyoneResult =
      const Right(<RingTargetResult>[]);

  @override
  Stream<List<MemberRing>> watchRings(RingScope scope) => _rings.stream;

  @override
  Future<Either<Failure, List<RingTargetResult>>> ringMember({
    required RingScope scope,
    required UserId userId,
  }) {
    return Future<Either<Failure, List<RingTargetResult>>>.value(memberResult);
  }

  @override
  Future<Either<Failure, List<RingTargetResult>>> ringEveryone({
    required RingScope scope,
  }) {
    return Future<Either<Failure, List<RingTargetResult>>>.value(
      everyoneResult,
    );
  }

  @override
  Future<Either<Failure, List<RingTargetResult>>> cancelRing({
    required RingScope scope,
    required UserId userId,
  }) async {
    return const Right(<RingTargetResult>[]);
  }
}
