import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:moonbase_skeleton/core/platform/android_sdk.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';

/// Android 13 is the first release that requires a runtime notification ask.
const androidNotificationPermissionSdk = 33;

/// Asks the system once for notification permission. Mount this when a base
/// is selected. There is no MoonBase dialog first: iOS only lists the app
/// under Settings → Notifications after this call.
class CallNotificationPermissionPrompt extends ConsumerStatefulWidget {
  const CallNotificationPermissionPrompt({super.key});

  @override
  ConsumerState<CallNotificationPermissionPrompt> createState() =>
      _CallNotificationPermissionPromptState();
}

class _CallNotificationPermissionPromptState
    extends ConsumerState<CallNotificationPermissionPrompt> {
  var _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_maybeAsk());
    });
  }

  Future<void> _maybeAsk() async {
    if (_started || !mounted) return;
    _started = true;
    final permission = ref.read(notificationPermissionProvider);
    // iOS always needs the ask. Android only from 13 (API 33).
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    if (!ios) {
      final sdk = await _sdkInt();
      if (!mounted || sdk < androidNotificationPermissionSdk) return;
    }
    // iOS: the OS status is the gate. A local flag would hide the system
    // prompt from testers who dismissed the old MoonBase dialog.
    if (ios) {
      if (await permission.isGranted()) return;
      if (!mounted) return;
      if (!await permission.isNotDetermined()) return;
      if (!mounted) return;
      try {
        await permission.request();
      } catch (error, stackTrace) {
        debugPrint(
          'notification permission request failed: $error\n$stackTrace',
        );
      }
      return;
    }
    if (await permission.wasAsked()) return;
    if (!mounted) return;
    if (await permission.isGranted()) return;
    if (!mounted) return;
    try {
      await permission.request();
    } catch (error, stackTrace) {
      debugPrint(
        'notification permission request failed: $error\n$stackTrace',
      );
    }
    try {
      await permission.markAsked();
    } catch (error, stackTrace) {
      debugPrint('notification permission flag failed: $error\n$stackTrace');
    }
  }

  Future<int> _sdkInt() async {
    try {
      return await ref.read(androidSdkProvider).sdkInt;
    } catch (error, stackTrace) {
      debugPrint('android sdk read failed: $error\n$stackTrace');
      return 0;
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Home mounts this on every tab. The prompt itself is mounted only once a
/// base is selected, so the Calendar tab and the Chats tab share one ask.
class CallNotificationPermissionGate extends StatelessWidget {
  const CallNotificationPermissionGate({super.key, required this.baseSelected});

  final bool baseSelected;

  @override
  Widget build(BuildContext context) {
    if (!baseSelected) return const SizedBox.shrink();
    return const CallNotificationPermissionPrompt();
  }
}
