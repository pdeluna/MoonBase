import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/presentation/captured_ago.dart';

/// Why a live share stopped on its own. A tap on Stop is not one of these.
enum LiveStopKind {
  /// [kLiveShareMax] after the last movement, or the short stillness window.
  still,

  /// [kLiveShareHardCap] after Live was turned on, or the short cap.
  cap,
}

/// Ongoing notification title.
String liveNotificationTitle(String baseName) =>
    'Sharing live location with $baseName';

/// Ongoing notification body.
String liveNotificationBody({required bool debugShort}) => debugShort
    ? 'Turns off after 3 minutes without moving'
    : 'Turns off after 2 hours without moving';

/// One-shot notification title when Live stops on its own.
const String liveStoppedTitle = 'Live location turned off';

/// One-shot notification body for [kind].
String liveStoppedBody({
  required LiveStopKind kind,
  required bool debugShort,
}) =>
    switch (kind) {
      LiveStopKind.still =>
        debugShort ? 'No movement for 3 minutes' : 'No movement for 2 hours',
      LiveStopKind.cap =>
        debugShort ? '10-minute limit reached' : '12-hour limit reached',
    };

/// Globe and list status. A member is not live once [MemberLocation.liveUntil]
/// has been reached, even if the field is still on the doc.
String locationStatusLabel(MemberLocation location, {required DateTime now}) {
  final ago = capturedAgo(location.capturedAt, now: now);
  if (isLiveShare(location, now: now)) return 'updated $ago';
  return 'last updated $ago';
}
