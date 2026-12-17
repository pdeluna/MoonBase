import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/presentation/captured_ago.dart';

/// `HH:MM` in the phone's local time.
String liveClockLabel(DateTime instant) {
  final local = instant.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

/// The Android notification sentence.
String liveNotificationText({
  required String baseName,
  required DateTime liveUntil,
}) =>
    'Sharing live location with $baseName until ${liveClockLabel(liveUntil)}';

/// Globe and list status. A member is not live once [MemberLocation.liveUntil]
/// has been reached, even if the field is still on the doc.
String locationStatusLabel(MemberLocation location, {required DateTime now}) {
  if (isLiveShare(location, now: now)) {
    return 'live until ${liveClockLabel(location.liveUntil!)}';
  }
  return 'last updated ${capturedAgo(location.capturedAt, now: now)}';
}
