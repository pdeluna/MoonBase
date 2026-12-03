import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/chat/domain/entities/chat_game.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/game_card.dart';

Widget _host(Widget child) => MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: child,
        ),
      ),
    );

void main() {
  testWidgets('dice card shows total and detail', (tester) async {
    await tester.pumpWidget(_host(
      const GameCard(
        game: DiceRollGame(
          source: GameSource.server,
          sides: 6,
          rolls: [3, 5],
        ),
        textColor: Colors.black,
      ),
    ));

    expect(find.text('8'), findsOneWidget);
    expect(find.text('3 + 5 on 2d6'), findsOneWidget);
  });

  testWidgets('local game with playedAt shows offline line; server does not',
      (tester) async {
    final playedAt = DateTime.utc(2026, 3, 15, 12, 30);
    await tester.pumpWidget(_host(
      GameCard(
        game: DiceRollGame(
          source: GameSource.local,
          sides: 6,
          rolls: const [3, 5],
          playedAt: playedAt,
        ),
        textColor: Colors.black,
      ),
    ));

    expect(
      find.textContaining('Rolled offline ·'),
      findsOneWidget,
    );

    await tester.pumpWidget(_host(
      const GameCard(
        game: DiceRollGame(
          source: GameSource.server,
          sides: 6,
          rolls: [3, 5],
        ),
        textColor: Colors.black,
      ),
    ));

    expect(find.textContaining('offline', findRichText: true), findsNothing);
    expect(find.textContaining('Offline'), findsNothing);
    expect(find.textContaining('Rolled offline'), findsNothing);
  });

  testWidgets('pick card shows every option; chosen is bold', (tester) async {
    await tester.pumpWidget(_host(
      const GameCard(
        game: PickGame(
          source: GameSource.server,
          options: ['Tacos', 'Pizza', 'Sushi'],
          index: 0,
        ),
        textColor: Colors.black,
      ),
    ));

    expect(find.text('Tacos'), findsWidgets);
    expect(find.text('Pizza'), findsOneWidget);
    expect(find.text('Sushi'), findsOneWidget);

    final pizza = tester.widget<Text>(find.text('Pizza'));
    expect(pizza.style?.fontWeight, FontWeight.w400);

    final sushi = tester.widget<Text>(find.text('Sushi'));
    expect(sushi.style?.fontWeight, FontWeight.w400);

    final tacos = tester
        .widgetList<Text>(find.text('Tacos'))
        .map((t) => t.style?.fontWeight)
        .toList();
    expect(tacos, everyElement(FontWeight.w700));
  });
}
