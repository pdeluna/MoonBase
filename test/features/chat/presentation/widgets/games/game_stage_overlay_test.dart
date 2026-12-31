import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/sync_status.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/member_presentation_provider.dart';
import 'package:moonbase_skeleton/features/chat/data/dice_colour_prefs.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/domain/entities/message.dart';
import 'package:moonbase_skeleton/features/chat/presentation/controllers/game_stage_controller.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/dice_colour_providers.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/dice_painter.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_animations.dart';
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

Message _otherServerDice() => Message(
      id: const MessageId('dice-other'),
      baseId: 'b1'.bid,
      userId: 'u2'.uid,
      content: 'IGNORED',
      createdAt: DateTime.now().toUtc(),
      syncStatus: SyncStatus.synced,
      game: const DiceRollGame(
        source: GameSource.server,
        sides: 6,
        rolls: [3, 5],
      ),
    );

const _longPrompt =
    'Who is doing the dishes tonight after dinner and then taking out the trash, recycling too?!!!!!!!!!!';

Message _localTenD20() => Message(
      id: const MessageId('dice-10d20'),
      baseId: 'b1'.bid,
      userId: 'u1'.uid,
      content: 'IGNORED',
      createdAt: DateTime.utc(2026, 1, 1),
      syncStatus: SyncStatus.localOnly,
      game: const DiceRollGame(
        source: GameSource.local,
        sides: 20,
        rolls: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
        prompt: _longPrompt,
        playedAt: null,
      ),
    );

late SharedPreferences _prefs;

Future<ProviderContainer> _pumpOverlay(
  WidgetTester tester, {
  required void Function(GameRequest request) onPlayAgain,
  bool disableAnimations = true,
}) async {
  final container = ProviderContainer(
    overrides: [
      sharedPrefsProvider.overrideWithValue(_prefs),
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
        data: MediaQueryData(disableAnimations: disableAnimations),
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

void _showOtherReveal(ProviderContainer container) {
  final stage = container.read(gameStageControllerProvider.notifier);
  stage.syncFeed(
    baseId: 'b1',
    currentUserId: 'u1',
    messages: const [],
  );
  stage.syncFeed(
    baseId: 'b1',
    currentUserId: 'u1',
    messages: [_otherServerDice()],
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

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
    expect(find.byTooltip('Close'), findsOneWidget);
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

  testWidgets('double tap Roll again calls onPlayAgain once', (tester) async {
    var calls = 0;
    final container = await _pumpOverlay(
      tester,
      onPlayAgain: (_) => calls++,
    );
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localDice());
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('Roll again'));
    await tester.tap(find.text('Roll again'));
    await tester.pump();

    expect(calls, 1);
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

  testWidgets('tapping the card while Rolling… keeps it open', (tester) async {
    final container = await _pumpOverlay(tester, onPlayAgain: (_) {});
    container.read(gameStageControllerProvider.notifier).startRolling(
          const MessageId('roll-1'),
          const DiceRollRequest(count: 2, sides: 6),
        );
    await tester.pump();

    await tester.tap(find.byType(Card));
    await tester.pump();

    expect(find.text('Rolling…'), findsOneWidget);
    expect(container.read(gameStageControllerProvider).current, isNotNull);
  });

  testWidgets('mine stays open past readoutHold; Close closes it',
      (tester) async {
    final container = await _pumpOverlay(tester, onPlayAgain: (_) {});
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localDice());
    await tester.pump();
    await tester.pump();

    expect(find.byType(Card), findsOneWidget);

    await tester.pump(
      GameStageOverlay.readoutHold + const Duration(seconds: 2),
    );

    expect(container.read(gameStageControllerProvider).current, isNotNull);
    expect(find.byType(Card), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pump();

    expect(container.read(gameStageControllerProvider).current, isNull);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('Close shows while rolling and closes it', (tester) async {
    final container = await _pumpOverlay(tester, onPlayAgain: (_) {});
    container.read(gameStageControllerProvider.notifier).startRolling(
          const MessageId('roll-1'),
          const DiceRollRequest(count: 2, sides: 6),
        );
    await tester.pump();

    expect(find.text('Rolling…'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pump();

    expect(container.read(gameStageControllerProvider).current, isNull);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('double tap Close leaves a queued other reveal open',
      (tester) async {
    final container = await _pumpOverlay(tester, onPlayAgain: (_) {});
    final stage = container.read(gameStageControllerProvider.notifier);
    stage.syncFeed(
      baseId: 'b1',
      currentUserId: 'u1',
      messages: const [],
    );
    stage.revealNow(_localDice());
    stage.syncFeed(
      baseId: 'b1',
      currentUserId: 'u1',
      messages: [_otherServerDice()],
    );
    await tester.pump();
    await tester.pump();

    expect(container.read(gameStageControllerProvider).current!.id, 'dice-1');
    expect(
      container.read(gameStageControllerProvider).queue.map((e) => e.id),
      ['dice-other'],
    );

    await tester.tap(find.byTooltip('Close'));
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();

    final current = container.read(gameStageControllerProvider).current;
    expect(current, isA<StageReveal>());
    expect(current!.id, 'dice-other');
    expect((current as StageReveal).isMine, isFalse);
    expect(find.byType(Card), findsOneWidget);
    expect(find.byTooltip('Close'), findsNothing);
  });

  testWidgets('tapping my card keeps it open; tapping outside closes it',
      (tester) async {
    final container = await _pumpOverlay(tester, onPlayAgain: (_) {});
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localDice());
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byType(Card));
    await tester.pump();

    expect(container.read(gameStageControllerProvider).current, isNotNull);
    expect(find.byType(Card), findsOneWidget);

    await tester.tapAt(const Offset(8, 8));
    await tester.pump();

    expect(container.read(gameStageControllerProvider).current, isNull);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('another member\'s reveal auto-dismisses after readoutHold',
      (tester) async {
    final container = await _pumpOverlay(tester, onPlayAgain: (_) {});
    _showOtherReveal(container);
    await tester.pump();
    await tester.pump();

    expect(find.byType(Card), findsOneWidget);
    expect(find.text('Roll again'), findsNothing);
    expect(find.byTooltip('Close'), findsNothing);
    final current = container.read(gameStageControllerProvider).current;
    expect(current, isA<StageReveal>());
    expect((current! as StageReveal).isMine, isFalse);

    await tester.pump(
      GameStageOverlay.readoutHold + const Duration(milliseconds: 10),
    );

    expect(container.read(gameStageControllerProvider).current, isNull);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets(
      'animations on: DiceRollView State survives settle; mine stays open',
      (tester) async {
    final container = await _pumpOverlay(
      tester,
      onPlayAgain: (_) {},
      disableAnimations: false,
    );
    container.read(gameStageControllerProvider.notifier).revealNow(
          _localDice().copyWith(
            game: const DiceRollGame(
              source: GameSource.local,
              sides: 6,
              rolls: [1, 2, 3, 4, 5, 6],
            ),
          ),
        );
    await tester.pump();

    final stateBefore = tester.state(find.byType(DiceRollView));
    expect(_dicePainter(tester).scene!.motion.physics, isFalse);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      identical(tester.state(find.byType(DiceRollView)), stateBefore),
      isTrue,
    );
    expect(_dicePainter(tester).progress.value, 1);
    expect(find.text('21'), findsOneWidget);
    expect(find.text('Roll again'), findsOneWidget);

    await tester.pump(
      GameStageOverlay.readoutHold + const Duration(seconds: 2),
    );

    expect(container.read(gameStageControllerProvider).current, isNotNull);
    expect(find.byType(Card), findsOneWidget);
    expect(
      identical(tester.state(find.byType(DiceRollView)), stateBefore),
      isTrue,
    );
  });

  testWidgets('physics throw waits on an empty tray, then plays and settles',
      (tester) async {
    final container = await _pumpOverlay(
      tester,
      onPlayAgain: (_) {},
      disableAnimations: false,
    );
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localDice());
    await tester.pump();
    final stateBefore = tester.state(find.byType(DiceRollView));
    expect(_dicePainter(tester).scene, isNull);

    for (var i = 0; i < 100 && _dicePainter(tester).scene == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(_dicePainter(tester).scene!.motion.physics, isTrue);

    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    await tester.pump();
    expect(
      identical(tester.state(find.byType(DiceRollView)), stateBefore),
      isTrue,
    );
    expect(_dicePainter(tester).progress.value, 1);
    await tester.tap(find.text('Roll again'));
    await tester.pump();
    expect(container.read(gameStageControllerProvider).current, isNull);
  });

  testWidgets('closing the card while physics computes leaves the stage empty',
      (tester) async {
    final container = await _pumpOverlay(
      tester,
      onPlayAgain: (_) {},
      disableAnimations: false,
    );
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localDice());
    await tester.pump();
    expect(_dicePainter(tester).scene, isNull);

    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    expect(find.byType(DiceRollView), findsNothing);

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(container.read(gameStageControllerProvider).current, isNull);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('dice are Moonstone by default and for an unknown saved colour',
      (tester) async {
    final container = await _pumpOverlay(tester, onPlayAgain: (_) {});
    _showOtherReveal(container);
    await tester.pump();
    await tester.pump();
    expect(_dicePainter(tester).scene!.colour, DiceColour.moonstone);

    await _prefs.setString(diceColourKey, 'plaid');
    container.invalidate(diceColourProvider);
    await tester.pump();
    expect(_dicePainter(tester).scene!.colour, DiceColour.moonstone);
  });

  testWidgets('a colour change keeps the same throw and survives a restart',
      (tester) async {
    final container = await _pumpOverlay(
      tester,
      onPlayAgain: (_) {},
      disableAnimations: false,
    );
    container
        .read(gameStageControllerProvider.notifier)
        .revealNow(_localTenD20());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final before = _dicePainter(tester);
    final motion = before.scene!.motion;
    final progress = before.progress.value;

    await container.read(diceColourProvider.notifier).set(DiceColour.night);
    await tester.pump();
    final after = _dicePainter(tester);
    expect(after.scene!.colour, DiceColour.night);
    expect(identical(after.scene!.motion, motion), isTrue);
    expect(after.progress.value, progress);

    final restarted = ProviderContainer(
      overrides: [sharedPrefsProvider.overrideWithValue(_prefs)],
    );
    addTearDown(restarted.dispose);
    expect(restarted.read(diceColourProvider), DiceColour.night);
  });

  testWidgets('scales to fit above a 300px keyboard without throwing',
      (tester) async {
    final container = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(_prefs),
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
        .revealNow(_localTenD20());
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text(_longPrompt), findsOneWidget);
    expect(find.text('Roll again'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);

    final prompt = tester.widget<Text>(find.text(_longPrompt));
    final detail = tester.widget<Text>(
      find.text('1 + 2 + 3 + 4 + 5 + 6 + 7 + 8 + 9 + 10 on 10d20'),
    );
    expect(prompt.maxLines, isNull);
    expect(detail.maxLines, isNull);

    final promptRect = tester.getRect(find.text(_longPrompt));
    final closeRect = tester.getRect(find.byTooltip('Close'));
    expect(promptRect.overlaps(closeRect), isFalse);
  });

  testWidgets('renders unscaled in a tall viewport', (tester) async {
    final container = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(_prefs),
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

DicePainter _dicePainter(WidgetTester tester) => tester
    .widget<CustomPaint>(find.descendant(
      of: find.byType(DiceRollView),
      matching: find.byType(CustomPaint),
    ))
    .painter! as DicePainter;
