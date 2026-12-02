import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/features/calls/data/answer_without_unlocking_prefs.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/answer_without_unlocking_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/answer_without_unlocking_sync.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('sends on start and again when the setting changes',
      (WidgetTester tester) async {
    final SharedPreferences prefs = await _prefs();
    final _RecordingPresenter presenter = _RecordingPresenter();
    await _pump(tester, prefs: prefs, presenter: presenter);

    expect(presenter.sent, <bool>[true]);

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(AnswerWithoutUnlockingSync)),
    );
    await container.read(answerWithoutUnlockingProvider.notifier).set(false);
    await tester.pumpAndSettle();

    expect(presenter.sent, <bool>[true, false]);
    expect(prefs.getBool(answerWithoutUnlockingKey), isFalse);
  });

  testWidgets('a failed send is sent again on the next start',
      (WidgetTester tester) async {
    final SharedPreferences prefs = await _prefs();
    final _RecordingPresenter presenter = _RecordingPresenter()..fail = true;
    await _pump(tester, prefs: prefs, presenter: presenter);
    await tester.pump();

    expect(presenter.sent, <bool>[true]);

    presenter.fail = false;
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, prefs: prefs, presenter: presenter);

    expect(presenter.sent, <bool>[true, true]);
  });
}

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return SharedPreferences.getInstance();
}

Future<void> _pump(
  WidgetTester tester, {
  required SharedPreferences prefs,
  required _RecordingPresenter presenter,
}) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        ringPresenterProvider.overrideWithValue(presenter),
      ],
      child: const MaterialApp(
        home: AnswerWithoutUnlockingSync(child: SizedBox.shrink()),
      ),
    ),
  );
}

class _RecordingPresenter implements RingPresenter {
  final List<bool> sent = <bool>[];
  bool fail = false;

  @override
  Future<void> setAnswerWithoutUnlocking(bool enabled) async {
    sent.add(enabled);
    if (fail) throw StateError('failed');
  }

  @override
  Future<void> setAppearance(RingAppearance appearance) async {}

  @override
  Future<void> show(RingPayload ring) async {}

  @override
  Future<ShownRing?> current(String baseId, String callId) async => null;

  @override
  Future<void> cancel(RingCancelPayload cancel) async {}

  @override
  Future<void> showMissed({
    required String baseId,
    required String callId,
    required String callerName,
  }) async {}

  @override
  Future<PendingRingAccept?> readAndClearPendingAccept() async => null;

  @override
  Future<String?> readAndClearPendingBaseOpen() async => null;

  @override
  Stream<void> get pendingChanges => const Stream<void>.empty();

  @override
  Future<LockedCall?> readLockedCall() async => null;

  @override
  Future<void> endLockedCall() async {}

  @override
  Future<void> requestDismissKeyguard() async {}

  @override
  Stream<LockedCall?> get lockedCallChanges =>
      const Stream<LockedCall?>.empty();
}
