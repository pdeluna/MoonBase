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

  testWidgets(
      'asks the system once on Android 13 when permission is not granted', (
    tester,
  ) async {
    final permission = _Permission();

    await pumpGate(
      tester,
      sdk: 33,
      permission: permission,
      baseSelected: true,
    );

    expect(find.text('Get notified about calls'), findsNothing);
    expect(find.text('Not now'), findsNothing);
    expect(permission.requests, 1);
    expect(permission.asked, isTrue);
  });

  testWidgets(
    'asks the system on iOS with no app dialog',
    (tester) async {
      final permission = _Permission();

      await pumpGate(
        tester,
        sdk: 0,
        permission: permission,
        baseSelected: true,
      );

      expect(find.text('Get notified about messages'), findsNothing);
      expect(find.text('Get notified about calls'), findsNothing);
      expect(permission.requests, 1);
      expect(permission.asked, isFalse);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'on iOS a determined status does not ask',
    (tester) async {
      final determined = _Permission(notDetermined: false);
      await pumpGate(
        tester,
        sdk: 0,
        permission: determined,
        baseSelected: true,
      );
      expect(determined.requests, 0);
      expect(determined.asked, isFalse);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'on iOS the local asked flag does not block a notDetermined status',
    (tester) async {
      final staleFlag = _Permission(asked: true);
      await pumpGate(
        tester,
        sdk: 0,
        permission: staleFlag,
        baseSelected: true,
      );
      expect(staleFlag.requests, 1);
      expect(staleFlag.asked, isTrue);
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
  _Permission({
    this.granted = false,
    this.asked = false,
    this.notDetermined = true,
  });

  final bool granted;
  final bool notDetermined;
  bool asked;
  var requests = 0;

  @override
  Future<bool> isGranted() async => granted;

  @override
  Future<bool> isNotDetermined() async => notDetermined;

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
