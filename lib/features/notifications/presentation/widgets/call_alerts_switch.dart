import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/presentation/failure_snackbar.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/device_registration_providers.dart';
import 'package:moonbase_skeleton/features/notifications/presentation/providers/member_call_settings_providers.dart';

/// On means this member is alerted when a call starts in [baseId].
class CallAlertsSwitch extends ConsumerWidget {
  const CallAlertsSwitch({
    super.key,
    required this.baseId,
    required this.baseName,
  });

  final BaseId baseId;
  final String baseName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final UserId? userId = ref.watch(signedInUserIdProvider).asData?.value;
    final settings = ref.watch(memberCallSettingsProvider(baseId));
    final bool alertsOn = !(settings.asData?.value.callStartedMuted ?? false);
    final bool canChange = userId != null && settings.hasValue;

    return SwitchListTile(
      key: Key('call-alerts-${baseId.value}'),
      title: Text(baseName),
      value: alertsOn,
      onChanged: canChange
          ? (bool enabled) {
              final UserId? uid =
                  ref.read(signedInUserIdProvider).asData?.value;
              if (uid == null) return;
              unawaited(
                _setCallAlerts(
                  context: context,
                  ref: ref,
                  baseId: baseId,
                  userId: uid,
                  muted: !enabled,
                ),
              );
            }
          : null,
    );
  }
}

Future<void> _setCallAlerts({
  required BuildContext context,
  required WidgetRef ref,
  required BaseId baseId,
  required UserId userId,
  required bool muted,
}) async {
  final result =
      await ref.read(memberCallSettingsRepositoryProvider).setCallStartedMuted(
            baseId: baseId,
            userId: userId,
            muted: muted,
          );
  if (!context.mounted) return;
  result.match(
    (Failure failure) => showFailureSnackBar(context, failure),
    (_) {},
  );
}
