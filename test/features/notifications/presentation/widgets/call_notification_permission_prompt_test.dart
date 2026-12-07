import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moonbase_skeleton/core/platform/android_sdk.dart';
import 'package:moonbase_skeleton/features/notifications/domain/repositories/notification_permission.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/widgets/call_notification_permission_prompt.dart';

void main() {
  Future<void> pumpGate(
    WidgetTester tester, {
    required int sdk,
    required _Permission permission,
    required bool baseSelected,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          androidSdkProvider.overrideWithValue(_Sdk(sdk)),
          notificationPermissionProvider.overrideWithValue(permission),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: CallNotificationPermissionGate(baseSelected: baseSelected),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('stays quiet until a base is selected', (tester) async {
    final permission = _Permission();

    await pumpGate(
      tester,
      sdk: 34,
      permission: permission,
      baseSelected: false,
    );

    expect(find.text('Get notified about calls'), findsNothing);
    expect(permission.requests, 0);
    expect(permission.asked, isFalse);
  });

  testWidgets('asks once on Android 13 when permission is not granted', (
    tester,
  ) async {
    final permission = _Permission();

    await pumpGate(
      tester,
      sdk: 33,
      permission: permission,
      baseSelected: true,
    );

    expect(find.text('Get notified about calls'), findsOneWidget);
    expect(
      find.text(
        'MoonBase uses notifications to tell you when someone in your '
        'base starts a call or rings you.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(permission.requests, 1);
    expect(permission.asked, isTrue);
  });

  testWidgets('Not now records the ask without requesting', (tester) async {
    final permission = _Permission();

    await pumpGate(
      tester,
      sdk: 34,
      permission: permission,
      baseSelected: true,
    );
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(permission.requests, 0);
    expect(permission.asked, isTrue);
  });

    testWidgets(
    'asks on iOS with the messages copy',
    (tester) async {
      final permission = _Permission();

      await pumpGate(
        tester,
        sdk: 0,
        permission: permission,
        baseSelected: true,
      );

      expect(find.text('Get notified about messages'), findsOneWidget);
      expect(find.text('Get notified about calls'), findsNothing);

      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();

      expect(permission.requests, 1);
      expect(permission.asked, isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('does not ask below Android 13, when granted, or when asked', (
    tester,
  ) async {
    for (final permission in [
      _Permission(),
      _Permission(granted: true),
      _Permission(asked: true),
    ]) {
      await pumpGate(
        tester,
        sdk: permission.granted || permission.asked ? 34 : 32,
        permission: permission,
        baseSelected: true,
      );
      expect(find.text('Get notified about calls'), findsNothing);
      expect(permission.requests, 0);
    }
  });
}

class _Sdk implements AndroidSdk {
  const _Sdk(this.value);

  final int value;

  @override
  Future<int> get sdkInt async => value;
}

class _Permission implements NotificationPermission {
  _Permission({this.granted = false, this.asked = false});

  final bool granted;
  bool asked;
  var requests = 0;

  @override
  Future<bool> isGranted() async => granted;

  @override
  Future<bool> wasAsked() async => asked;

  @override
  Future<void> request() async {
    requests += 1;
  }

  @override
  Future<void> markAsked() async {
    asked = true;
  }
}
