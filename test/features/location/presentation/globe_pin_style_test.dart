import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_flight.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_marker.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_pin_style.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/location_globe.dart';

void main() {
  test('labels show from region scale, or for the member last picked', () {
    expect(labelVisibleAt(0, isFocused: false), isFalse);
    expect(labelVisibleAt(0, isFocused: true), isTrue);
    expect(labelVisibleAt(kLabelsFromZoom, isFocused: false), isTrue);
    expect(labelVisibleAt(kGlobeFocusZoom, isFocused: false), isTrue);
  });

  Future<void> pumpMarker(
    WidgetTester tester, {
    bool showLabel = true,
    bool isStale = false,
    VoidCallback? onTap,
  }) =>
      tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: GlobeMarker(
              label: 'Mom',
              statusLabel: 'last updated 4 min ago',
              isMe: false,
              isStale: isStale,
              showLabel: showLabel,
              onTap: onTap ?? () {},
            ),
          ),
        ),
      );

  testWidgets('the marker is the same size with or without its name',
      (tester) async {
    await pumpMarker(tester, showLabel: true);
    final withName = tester.getSize(find.byType(GlobeMarker));
    await pumpMarker(tester, showLabel: false);
    final withoutName = tester.getSize(find.byType(GlobeMarker));

    expect(withName, const Size(GlobeMarker.width, GlobeMarker.height));
    expect(withoutName, withName);
  });

  testWidgets('a hidden name is transparent, not removed', (tester) async {
    await pumpMarker(tester, showLabel: false);

    final nameOpacity = tester.widget<Opacity>(
      find.ancestor(of: find.text('Mom'), matching: find.byType(Opacity)).first,
    );
    expect(nameOpacity.opacity, 0);
  });

  testWidgets('a stale marker is faint', (tester) async {
    await pumpMarker(tester, isStale: true);

    final outer = tester.widget<Opacity>(
      find
          .descendant(
            of: find.byType(GlobeMarker),
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(outer.opacity, LocationGlobe.staleAlpha);
  });

  testWidgets('tapping the pin picks the member', (tester) async {
    var taps = 0;
    await pumpMarker(tester, onTap: () => taps++);

    await tester.tap(find.byIcon(Icons.location_on));

    expect(taps, 1);
  });
}
