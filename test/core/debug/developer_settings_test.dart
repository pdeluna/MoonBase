import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/core/debug/developer_settings.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/legacy/screens/profile_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a release build ignores a stored short-live flag and does not write',
      () async {
    SharedPreferences.setMockInitialValues({
      kDeveloperShortLiveLocationKey: true,
    });
    final prefs = await SharedPreferences.getInstance();
    final stored = readDeveloperSettings(prefs, debugMode: false);
    expect(stored, DeveloperSettings.off);

    final controller = DeveloperSettingsController(
      prefs: prefs,
      debugMode: false,
    );
    addTearDown(controller.dispose);
    await controller.setShortLiveLocation(true);

    expect(controller.state.shortLiveLocation, isFalse);
    expect(prefs.getBool(kDeveloperShortLiveLocationKey), isTrue);
  });

  testWidgets('the developer section is hidden outside a debug build',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: DeveloperSettingsSection(debugMode: false),
          ),
        ),
      ),
    );

    expect(find.text(DeveloperSettingsSection.sectionTitle), findsNothing);
    expect(find.text(DeveloperSettingsSection.shortLiveTitle), findsNothing);
  });

  testWidgets('the short-live switch is off until turned on', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
        child: const MaterialApp(
          home: Scaffold(body: DeveloperSettingsSection(debugMode: true)),
        ),
      ),
    );

    SwitchListTile tile() => tester.widget<SwitchListTile>(
          find.byKey(const Key('short-live-location-switch')),
        );

    expect(find.text('Developer'), findsOneWidget);
    expect(tile().value, isFalse);
    expect(
        find.text(DeveloperSettingsSection.shortLiveSubtitle), findsOneWidget);

    await tester.tap(find.byKey(const Key('short-live-location-switch')));
    await tester.pumpAndSettle();

    expect(tile().value, isTrue);
    expect(prefs.getBool(kDeveloperShortLiveLocationKey), isTrue);
  });
}
