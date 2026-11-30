import 'package:flutter/foundation.dart';

import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/notifications/domain/usecases/unregister_device.dart';

/// Reads the signed-in user when the sign-out hook runs.
///
/// [readUserId] is called inside this function, so a hook created at app
/// start still sees the user who is signing out. No uid is a no-op.
Future<void> unregisterCurrentDevice({
  required UserId? Function() readUserId,
  required UnregisterDevice unregister,
}) async {
  final userId = readUserId();
  if (userId == null) return;
  final result = await unregister(userId);
  result.match(
    (failure) => debugPrint('device unregister failed: $failure'),
    (_) {},
  );
}
