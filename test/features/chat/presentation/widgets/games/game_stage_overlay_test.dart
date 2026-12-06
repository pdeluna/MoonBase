import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/presentation/controllers/game_stage_controller.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_stage_overlay.dart';

Message _localDice() => Message(
      id: const MessageId('dice-1'),
      baseId: 'b1'.bid,
      userId: 'u1'.uid,
      content: 'IGNORED',
      createdAt: DateTime.utc(2026, 1, 1),
      syncStatus: SyncStatus.localOnly,
      game: DiceRollGame(
        source: GameSource.local,
        sides: 6,
        rolls: const [3, 5],
        playedAt: DateTime.utc(2026, 1, 1, 12),
      ),
    );

Future<ProviderContainer> _pumpOverlay(
  WidgetTester tester, {
  required void Function(GameRequest request) onPlayAgain,
}) async {
  final container = ProviderContainer(
    overrides: [
      memberPresentationProvider.overrideWith(
        (ref, id) => const MemberPresentation(
          nickname: 'alice',
          nameColor: Colors.blue,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Scaffold(
            body: GameStageOverlay(onPlayAgain: onPlayAgain),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  testWidgets('empty stage shows no Card', (tester) async {
    await _pumpOverlay(tester, onPlayAgain: (_) {});
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('revealNow with reduce-motion shows readout and Roll again',
      (tester) async {
    final container = await _pumpOverlay(tester, onPlayAgain: (_) {});
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localDice());
    await tester.pump();
    await tester.pump(); // post-frame settle

    expect(find.text('8'), findsOneWidget);
    expect(find.text('Roll again'), findsOneWidget);
  });

  testWidgets('Roll again calls onPlayAgain and empties the stage',
      (tester) async {
    GameRequest? again;
    final container = await _pumpOverlay(
      tester,
      onPlayAgain: (request) => again = request,
    );
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localDice());
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('Roll again'));
    await tester.pump();

    expect(again, isA<DiceRollRequest>());
    final dice = again! as DiceRollRequest;
    expect(dice.count, 2);
    expect(dice.sides, 6);
    expect(container.read(gameStageControllerProvider).current, isNull);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('startRolling shows Rolling…; tap outside empties stage',
      (tester) async {
    final container = await _pumpOverlay(tester, onPlayAgain: (_) {});
    container.read(gameStageControllerProvider.notifier).startRolling(
          const MessageId('roll-1'),
          const DiceRollRequest(count: 2, sides: 6),
        );
    await tester.pump();

    expect(find.text('Rolling…'), findsOneWidget);
    expect(find.text('Roll again'), findsNothing);

    await tester.tapAt(const Offset(8, 8));
    await tester.pump();

    expect(container.read(gameStageControllerProvider).current, isNull);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('auto-dismiss after readoutHold', (tester) async {
    final container = await _pumpOverlay(tester, onPlayAgain: (_) {});
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localDice());
    await tester.pump();
    await tester.pump();

    expect(find.byType(Card), findsOneWidget);

    await tester.pump(
      GameStageOverlay.readoutHold + const Duration(milliseconds: 10),
    );

    expect(container.read(gameStageControllerProvider).current, isNull);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('scales to fit above a 300px keyboard without throwing',
      (tester) async {
    final container = ProviderContainer(
      overrides: [
        memberPresentationProvider.overrideWith(
          (ref, id) => const MemberPresentation(
            nickname: 'alice',
            nameColor: Colors.blue,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MediaQuery(
          data: MediaQueryData(
            size: Size(360, 240),
            viewInsets: EdgeInsets.only(bottom: 300),
            disableAnimations: true,
          ),
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 360,
                height: 240,
                child: GameStageOverlay(onPlayAgain: _noopPlayAgain),
              ),
            ),
          ),
        ),
      ),
    );
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localDice());
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('8'), findsOneWidget);
  });

  testWidgets('renders unscaled in a tall viewport', (tester) async {
    final container = ProviderContainer(
      overrides: [
        memberPresentationProvider.overrideWith(
          (ref, id) => const MemberPresentation(
            nickname: 'alice',
            nameColor: Colors.blue,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MediaQuery(
          data: MediaQueryData(
            size: Size(360, 700),
            disableAnimations: true,
          ),
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 360,
                height: 700,
                child: GameStageOverlay(onPlayAgain: _noopPlayAgain),
              ),
            ),
          ),
        ),
      ),
    );
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localDice());
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('8'), findsOneWidget);

    final RenderBox fitted = tester.renderObject(
      find.byKey(const Key('game-stage-scale')),
    ) as RenderBox;
    final RenderBox constrained = tester.renderObject(
      find.byKey(const Key('game-stage-card-constraints')),
    ) as RenderBox;
    expect(fitted.size.width, closeTo(constrained.size.width, 0.5));
    expect(fitted.size.height, closeTo(constrained.size.height, 0.5));
  });
}

void _noopPlayAgain(GameRequest request) {}
