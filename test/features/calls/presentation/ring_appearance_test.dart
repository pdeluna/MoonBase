import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';
import 'package:moonbase_skeleton/features/calls/presentation/ring_appearance.dart';
import 'package:moonbase_skeleton/features/calls/presentation/widgets/ring_appearance_sync.dart';
import 'package:moonbase_skeleton/features/theme/presentation/providers/theme_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final ThemeData light = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF06B6D4),
      brightness: Brightness.light,
    ),
  );
  final ThemeData dark = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF06B6D4),
      brightness: Brightness.dark,
    ),
    scaffoldBackgroundColor: const Color(0xFF1A1C2C),
  );

  test('appearance is the theme on screen', () {
    final RingAppearance lightAppearance =
        ringAppearanceFrom(light, ThemeMode.light);
    expect(lightAppearance.mode, 'light');
    expect(
      lightAppearance.background,
      light.scaffoldBackgroundColor.toARGB32(),
    );
    expect(lightAppearance.primaryText, light.colorScheme.onSurface.toARGB32());
    expect(
      lightAppearance.secondaryText,
      light.colorScheme.onSurfaceVariant.toARGB32(),
    );
    expect(
      lightAppearance.track,
      light.colorScheme.surfaceContainerHighest.toARGB32(),
    );
    expect(lightAppearance.thumb, light.colorScheme.surface.toARGB32());
    expect(lightAppearance.accept, light.colorScheme.primary.toARGB32());
    expect(lightAppearance.decline, light.colorScheme.error.toARGB32());

    final RingAppearance darkAppearance =
        ringAppearanceFrom(dark, ThemeMode.dark);
    expect(darkAppearance.mode, 'dark');
    expect(darkAppearance.background, const Color(0xFF1A1C2C).toARGB32());
    expect(darkAppearance.accept, dark.colorScheme.primary.toARGB32());
    expect(darkAppearance.decline, dark.colorScheme.error.toARGB32());
    expect(ringAppearanceFrom(light, ThemeMode.system).mode, 'light');
  });

  testWidgets('sends on start and again when the theme changes',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final _RecordingPresenter presenter = _RecordingPresenter();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          currentUserProvider.overrideWith(
            (ref) => const AsyncData<User?>(null),
          ),
          ringPresenterProvider.overrideWithValue(presenter),
        ],
        child: _Host(light: light, dark: dark),
      ),
    );
    await tester.pump();

    expect(presenter.sent, hasLength(1));
    expect(presenter.sent.single.mode, 'light');
    expect(
      presenter.sent.single.background,
      light.scaffoldBackgroundColor.toARGB32(),
    );

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(RingAppearanceSync)),
    );
    await container.read(themeControllerProvider.notifier).set(ThemeMode.dark);
    await tester.pumpAndSettle();

    expect(presenter.sent.length, greaterThan(1));
    expect(presenter.sent.first.mode, 'light');
    expect(presenter.sent.last.mode, 'dark');
    expect(presenter.sent.last.background, const Color(0xFF1A1C2C).toARGB32());
    expect(
      presenter.sent.last.accept,
      dark.colorScheme.primary.toARGB32(),
    );
    expect(presenter.sent.last.decline, dark.colorScheme.error.toARGB32());
  });
}

class _Host extends ConsumerWidget {
  const _Host({required this.light, required this.dark});

  final ThemeData light;
  final ThemeData dark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeMode mode = ref.watch(themeControllerProvider);
    return MaterialApp(
      theme: light,
      darkTheme: dark,
      themeMode: mode,
      home: const RingAppearanceSync(child: SizedBox.shrink()),
    );
  }
}

class _RecordingPresenter implements RingPresenter {
  final List<RingAppearance> sent = <RingAppearance>[];

  @override
  Future<void> setAppearance(RingAppearance appearance) async {
    sent.add(appearance);
  }

  @override
  Future<void> setAnswerWithoutUnlocking(bool enabled) async {}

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
