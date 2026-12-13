import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/toybox_sheet.dart';

void main() {
  Future<GameRequest?> openToybox(WidgetTester tester) async {
    GameRequest? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await ToyboxSheet.show(context);
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('dice: more dice twice, d20, Roll → DiceRollRequest(3, 20)',
      (tester) async {
    GameRequest? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await ToyboxSheet.show(context);
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dice'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More dice'));
    await tester.pump();
    await tester.tap(find.byTooltip('More dice'));
    await tester.pump();

    await tester.tap(find.widgetWithText(ChoiceChip, 'd20'));
    await tester.pump();

    await tester.tap(find.text('Roll'));
    await tester.pumpAndSettle();

    expect(result, isA<DiceRollRequest>());
    final dice = result! as DiceRollRequest;
    expect(dice.count, 3);
    expect(dice.sides, 20);
    expect(find.text('Toybox'), findsNothing);
  });

  testWidgets('pick with blank option shows error and stays open',
      (tester) async {
    await openToybox(tester);

    await tester.tap(find.text('Pick for me'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), 'Tacos');
    await tester.pump();

    await tester.tap(find.text('Spin'));
    await tester.pump();

    expect(find.text("Options can't be blank."), findsOneWidget);
    expect(find.text('Pick for me'), findsWidgets);
  });

  testWidgets('pick normalizes options on Spin', (tester) async {
    GameRequest? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await ToyboxSheet.show(context);
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pick for me'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '  Tacos ');
    await tester.enterText(fields.at(2), 'Pizza');
    await tester.pump();

    await tester.tap(find.text('Spin'));
    await tester.pumpAndSettle();

    expect(result, isA<PickRequest>());
    final pick = result! as PickRequest;
    expect(pick.options, ['Tacos', 'Pizza']);
  });

  testWidgets('add and remove option without exception', (tester) async {
    await openToybox(tester);

    await tester.tap(find.text('Pick for me'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(3)); // prompt + 2 options

    await tester.tap(find.text('Add option'));
    await tester.pump();
    expect(find.byType(TextField), findsNWidgets(4));

    await tester.tap(find.byTooltip('Remove option').first);
    await tester.pump();
    await tester.pump(); // deferred dispose
    expect(find.byType(TextField), findsNWidgets(3));
  });

  testWidgets('tap outside a field unfocuses it, and drag can dismiss',
      (tester) async {
    await openToybox(tester);
    await tester.tap(find.text('Dice'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .keyboardDismissBehavior,
      ScrollViewKeyboardDismissBehavior.onDrag,
    );

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(
      tester
          .state<EditableTextState>(find.byType(EditableText))
          .widget
          .focusNode
          .hasFocus,
      isTrue,
    );

    await tester.tap(find.text('Number of dice'));
    await tester.pump();
    expect(
      tester
          .state<EditableTextState>(find.byType(EditableText))
          .widget
          .focusNode
          .hasFocus,
      isFalse,
    );
  });

  testWidgets('Back returns to the menu', (tester) async {
    await openToybox(tester);

    await tester.tap(find.text('Dice'));
    await tester.pumpAndSettle();
    expect(find.text('Number of dice'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Toybox'), findsOneWidget);
    expect(find.text('Heads or tails'), findsOneWidget);
  });
}
