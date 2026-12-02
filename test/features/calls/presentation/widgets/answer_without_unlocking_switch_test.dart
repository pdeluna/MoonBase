import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/features/calls/data/answer_without_unlocking_prefs.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/answer_without_unlocking_switch.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SharedPreferences> pump(
    WidgetTester tester, {
    Map<String, Object> initial = const <String, Object>{},
  }) async {
    SharedPreferences.setMockInitialValues(initial);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AnswerWithoutUnlockingSwitch()),
        ),
      ),
    );
    return prefs;
  }

  testWidgets('missing preference is on, and the switch writes the key',
      (WidgetTester tester) async {
    final SharedPreferences prefs = await pump(tester);

    SwitchListTile tile() {
      return tester.widget<SwitchListTile>(
        find.byKey(const Key('answer-without-unlocking-switch')),
      );
    }

    expect(tile().value, isTrue);

    await tester.tap(find.byKey(const Key('answer-without-unlocking-switch')));
    await tester.pumpAndSettle();

    expect(tile().value, isFalse);
    expect(prefs.getBool(answerWithoutUnlockingKey), isFalse);
  });
}
