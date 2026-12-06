import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_city_label.dart';

void main() {
  Future<void> pumpLabel(
    WidgetTester tester, {
    bool visible = true,
    bool onLeft = false,
  }) =>
      tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: GlobeCityLabel(
              name: 'Winnipeg',
              onLeft: onLeft,
              visible: visible,
            ),
          ),
        ),
      );

  testWidgets('the label is the same size shown or hidden', (tester) async {
    await pumpLabel(tester, visible: true);
    final shown = tester.getSize(find.byType(GlobeCityLabel));
    await pumpLabel(tester, visible: false);
    final hidden = tester.getSize(find.byType(GlobeCityLabel));

    expect(shown, const Size(GlobeCityLabel.width, GlobeCityLabel.height));
    expect(hidden, shown);
  });

  testWidgets('a hidden label draws nothing', (tester) async {
    await pumpLabel(tester, visible: false);

    expect(find.text('Winnipeg'), findsNothing);
  });

  testWidgets('the name sits right of the dot, or left when asked',
      (tester) async {
    await pumpLabel(tester);
    final centre = tester.getCenter(find.byType(GlobeCityLabel)).dx;
    expect(tester.getTopLeft(find.text('Winnipeg')).dx, greaterThan(centre));

    await pumpLabel(tester, onLeft: true);
    expect(tester.getTopRight(find.text('Winnipeg')).dx, lessThan(centre));
  });

  testWidgets('it ignores touches, so drags still turn the globe',
      (tester) async {
    await pumpLabel(tester);

    final ignore = tester.widget<IgnorePointer>(
      find
          .descendant(
            of: find.byType(GlobeCityLabel),
            matching: find.byType(IgnorePointer),
          )
          .first,
    );
    expect(ignore.ignoring, isTrue);
  });

  testWidgets('under a pin, the name shows without its dot', (tester) async {
    final dot = find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.decoration is BoxDecoration &&
          (widget.decoration! as BoxDecoration).shape == BoxShape.circle,
    );

    await pumpLabel(tester);
    expect(dot, findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: GlobeCityLabel(
            name: 'Winnipeg',
            onLeft: false,
            visible: true,
            showDot: false,
          ),
        ),
      ),
    );
    expect(find.text('Winnipeg'), findsOneWidget);
    expect(dot, findsNothing);
  });
}
