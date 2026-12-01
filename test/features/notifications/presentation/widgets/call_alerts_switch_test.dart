import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/presentation/failure_presenter.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/auth/domain/entities/user.dart';
import 'package:moonbase_skeleton/features/auth/presentation/providers/auth_providers.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base.dart';
import 'package:moonbase_skeleton/features/bases/presentation/providers/sidebar_providers.dart';
import 'package:moonbase_skeleton/features/notifications/domain/entities/member_call_settings.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/member_call_settings_repository.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/member_call_settings_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/widgets/call_alerts_switch.dart';
import 'package:moonbase_skeleton/legacy/screens/profile_screen.dart';

const UserId _bob = UserId('bob');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeSettings settings;

  setUp(() {
    settings = _FakeSettings(<String, bool>{
      'base-family': true,
      'base-work': false,
    });
  });

  tearDown(() => settings.close());

  Future<void> pumpProfile(
    WidgetTester tester, {
    required List<Base> bases,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          currentUserProvider.overrideWith(
            (ref) => const AsyncData<User?>(
              User(id: _bob, nickname: 'Bob'),
            ),
          ),
          signedInUserIdProvider.overrideWith(
            (ref) => const AsyncData<UserId?>(_bob),
          ),
          basesListProvider.overrideWith((ref) async => bases),
          memberCallSettingsRepositoryProvider.overrideWithValue(settings),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('one switch per base, reflecting and writing that base',
      (WidgetTester tester) async {
    await pumpProfile(
      tester,
      bases: <Base>[
        _base('base-family', 'Family'),
        _base('base-work', 'Work'),
      ],
    );

    expect(find.text('Call started alerts'), findsOneWidget);
    expect(find.byType(CallAlertsSwitch), findsNWidgets(2));

    final double darkMode = tester.getTopLeft(find.text('Dark Mode')).dy;
    final double sounds = tester.getTopLeft(find.text('Call sounds')).dy;
    final double alerts =
        tester.getTopLeft(find.text('Call started alerts')).dy;
    final double logout = tester.getTopLeft(find.text('Log out')).dy;
    expect(sounds, greaterThan(darkMode));
    expect(alerts, greaterThan(sounds));
    expect(logout, greaterThan(alerts));

    expect(_switchValue(tester, 'base-family'), isFalse);
    expect(_switchValue(tester, 'base-work'), isTrue);

    await tester.tap(find.byKey(const Key('call-alerts-base-work')));
    await tester.pumpAndSettle();

    expect(settings.writes.single, ('base-work', 'bob', true));
    expect(_switchValue(tester, 'base-work'), isFalse);
    expect(_switchValue(tester, 'base-family'), isFalse);

    await tester.tap(find.byKey(const Key('call-alerts-base-family')));
    await tester.pumpAndSettle();

    expect(
      settings.writes,
      <(String, String, bool)>[
        ('base-work', 'bob', true),
        ('base-family', 'bob', false),
      ],
    );
    expect(_switchValue(tester, 'base-family'), isTrue);
  });

  testWidgets('a failed write shows the failure and keeps the stored switch',
      (WidgetTester tester) async {
    settings.failWith = const NetworkFailure('offline');
    await pumpProfile(
      tester,
      bases: <Base>[_base('base-work', 'Work')],
    );

    expect(_switchValue(tester, 'base-work'), isTrue);

    await tester.tap(find.byKey(const Key('call-alerts-base-work')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    expect(find.text(kNetworkErrorCopy), findsOneWidget);
    expect(_switchValue(tester, 'base-work'), isTrue);
    expect(settings.mutedByBase['base-work'], isFalse);
  });

  testWidgets('no bases hides the Call started alerts section',
      (WidgetTester tester) async {
    await pumpProfile(tester, bases: const <Base>[]);

    expect(find.text('Dark Mode'), findsOneWidget);
    expect(find.text('Call sounds'), findsOneWidget);
    expect(find.text('Call started alerts'), findsNothing);
    expect(find.byType(CallAlertsSwitch), findsNothing);
  });
}

bool _switchValue(WidgetTester tester, String baseId) {
  return tester
      .widget<SwitchListTile>(find.byKey(Key('call-alerts-$baseId')))
      .value;
}

Base _base(String id, String name) {
  return Base(
    id: BaseId(id),
    name: name,
    ownerUserId: const UserId('ada'),
    createdAt: DateTime.utc(2026, 1, 1),
  );
}

class _FakeSettings implements MemberCallSettingsRepository {
  _FakeSettings(this.mutedByBase);

  final Map<String, bool> mutedByBase;
  Failure? failWith;
  final List<(String, String, bool)> writes = <(String, String, bool)>[];
  final Map<String, StreamController<MemberCallSettings>> _controllers =
      <String, StreamController<MemberCallSettings>>{};

  @override
  Stream<MemberCallSettings> watch({
    required BaseId baseId,
    required UserId userId,
  }) {
    final StreamController<MemberCallSettings> controller =
        StreamController<MemberCallSettings>();
    controller.onListen = () {
      controller.add(
        MemberCallSettings(
          callStartedMuted: mutedByBase[baseId.value] ?? false,
        ),
      );
    };
    _controllers[baseId.value] = controller;
    return controller.stream;
  }

  @override
  Future<Either<Failure, void>> setCallStartedMuted({
    required BaseId baseId,
    required UserId userId,
    required bool muted,
  }) async {
    writes.add((baseId.value, userId.value, muted));
    final Failure? failure = failWith;
    if (failure != null) {
      failWith = null;
      return Left<Failure, void>(failure);
    }
    mutedByBase[baseId.value] = muted;
    final StreamController<MemberCallSettings>? controller =
        _controllers[baseId.value];
    if (controller != null && !controller.isClosed) {
      controller.add(MemberCallSettings(callStartedMuted: muted));
    }
    return const Right<Failure, void>(null);
  }

  Future<void> close() async {
    for (final StreamController<MemberCallSettings> controller
        in _controllers.values) {
      if (!controller.isClosed) await controller.close();
    }
  }
}
