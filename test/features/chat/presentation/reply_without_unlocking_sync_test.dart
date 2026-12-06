import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/features/chat/data/platform/chat_reply_bridge.dart';
import 'package:moonbase_skeleton/features/chat/data/reply_without_unlocking_prefs.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/reply_without_unlocking_providers.dart';
import 'package:moonbase_skeleton/features/chat/presentation/widgets/reply_without_unlocking_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('sends on start and again when the setting changes',
      (WidgetTester tester) async {
    final SharedPreferences prefs = await _prefs();
    final _RecordingBridge bridge = _RecordingBridge();
    await _pump(tester, prefs: prefs, bridge: bridge);

    expect(bridge.sent, <bool>[false]);

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(ReplyWithoutUnlockingSync)),
    );
    await container.read(replyWithoutUnlockingProvider.notifier).set(true);
    await tester.pumpAndSettle();

    expect(bridge.sent, <bool>[false, true]);
    expect(prefs.getBool(replyWithoutUnlockingKey), isTrue);
  });

  testWidgets('a failed send is sent again on the next start',
      (WidgetTester tester) async {
    final SharedPreferences prefs = await _prefs();
    final _RecordingBridge bridge = _RecordingBridge()..fail = true;
    await _pump(tester, prefs: prefs, bridge: bridge);
    await tester.pump();

    expect(bridge.sent, <bool>[false]);

    bridge.fail = false;
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, prefs: prefs, bridge: bridge);

    expect(bridge.sent, <bool>[false, false]);
  });
}

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return SharedPreferences.getInstance();
}

Future<void> _pump(
  WidgetTester tester, {
  required SharedPreferences prefs,
  required _RecordingBridge bridge,
}) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
      ],
      child: MaterialApp(
        home: ReplyWithoutUnlockingSync(
          bridge: bridge,
          child: const SizedBox.shrink(),
        ),
      ),
    ),
  );
}

class _RecordingBridge extends ChatReplyBridge {
  final List<bool> sent = <bool>[];
  bool fail = false;

  @override
  Future<void> setReplyWithoutUnlocking(bool enabled) async {
    sent.add(enabled);
    if (fail) throw StateError('failed');
  }
}
