import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/features/chat/data/dice_colour_prefs.dart';

import 'package:moonbase_skeleton/features/chat/domain/entities/game_request.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/dice_colour_providers.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/dice_painter.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/games/toybox_sheet.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Widget app(Widget child) => ProviderScope(
        overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
        child: child,
      );

  Future<GameRequest?> openToybox(WidgetTester tester) async {
    GameRequest? result;
    await tester.pumpWidget(app(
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
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('dice: more dice twice, d20, Roll → DiceRollRequest(3, 20)',
      (tester) async {
    GameRequest? result;
    await tester.pumpWidget(app(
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
    ));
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
    await tester.pumpWidget(app(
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
    ));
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

  testWidgets('tapping a dice colour selects and saves it', (tester) async {
    final semantics = tester.ensureSemantics();
    await openToybox(tester);
    await tester.tap(find.text('Dice'));
    await tester.pumpAndSettle();

    final casino = find.bySemanticsLabel(DiceColour.casino.label);
    expect(tester.getSize(casino), const Size(48, 48));
    await tester.tap(casino);
    await tester.pump();

    final container =
        ProviderScope.containerOf(tester.element(find.byType(ToyboxSheet)));
    expect(container.read(diceColourProvider), DiceColour.casino);
    expect(prefs.getString(diceColourKey), DiceColour.casino.name);
    expect(tester.getSemantics(casino), containsSemantics(isSelected: true));
    semantics.dispose();
  });

  testWidgets('dice panel fits a small screen with the keyboard open',
      (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    await openToybox(tester);
    await tester.tap(find.text('Dice'));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dice colour'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Roll'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('Roll')).bottom, lessThan(640 - 260));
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
