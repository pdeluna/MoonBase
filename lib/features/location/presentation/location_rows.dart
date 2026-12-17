import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/bases/domain/entities/base_member.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_feed.dart';
import 'package:moonbase_skeleton/features/location/domain/location_policy.dart';
import 'package:moonbase_skeleton/features/location/presentation/live_location_copy.dart';

/// Shown for a sharer whose name isn't known yet (members still loading or
/// failed to load) or who has no nickname.
const String kUnknownMemberName = 'A base member';

/// One row of the Location tab, and one pin on the globe.
@immutable
class LocationRow {
  const LocationRow({
    required this.uid,
    required this.name,
    required this.isMe,
    required this.lat,
    required this.lng,
    required this.agoLabel,
    required this.isApproximate,
    required this.isStale,
    this.isLive = false,
    this.place,
  });

  final UserId uid;
  final String name;
  final bool isMe;
  final double lat;
  final double lng;
  final String agoLabel;
  final bool isApproximate;
  final bool isStale;

  /// Sharing with a future `liveUntil`. The row shows a Live badge.
  final bool isLive;

  /// The nearest populated place, looked up on this phone; null until the
  /// place list has loaded, or if nothing is within 50 km.
  final String? place;

  @override
  bool operator ==(Object other) =>
      other is LocationRow &&
      other.uid == uid &&
      other.name == name &&
      other.isMe == isMe &&
      other.lat == lat &&
      other.lng == lng &&
      other.agoLabel == agoLabel &&
      other.isApproximate == isApproximate &&
      other.isStale == isStale &&
      other.isLive == isLive &&
      other.place == place;

  @override
  int get hashCode => Object.hash(
        uid,
        name,
        isMe,
        lat,
        lng,
        agoLabel,
        isApproximate,
        isStale,
        isLive,
        place,
      );
}

/// Joins the feed with member names (A5), sorts (D8), and flags rows as
/// approximate (D4) and stale (D7).
///
/// [members] is null while the member list is loading or after it failed.
/// The rows still show then, unfiltered and with [kUnknownMemberName]:
/// the feed can be cached while the one-shot member read hangs. Once the
/// members are loaded, only current members' rows show.
List<LocationRow> buildLocationRows({
  required LocationFeed feed,
  required List<BaseMember>? members,
  required UserId me,
  required DateTime now,
  String? Function(double lat, double lng)? placeOf,
}) {
  final nicknames = <UserId, String>{
    for (final m in members ?? const <BaseMember>[])
      m.userId: m.nickname.trim(),
  };
  final visible = members == null
      ? feed.locations
      : feed.locations.where((l) => nicknames.containsKey(l.uid));

  String nameFor(UserId uid) {
    if (uid == me) return 'You';
    final nickname = nicknames[uid];
    return (nickname == null || nickname.isEmpty)
        ? kUnknownMemberName
        : nickname;
  }

  return List<LocationRow>.unmodifiable([
    for (final l in sortForDisplay(visible, me: me))
      LocationRow(
        uid: l.uid,
        name: nameFor(l.uid),
        isMe: l.uid == me,
        lat: l.lat,
        lng: l.lng,
        agoLabel: locationStatusLabel(l, now: now),
        isApproximate: isApproximate(l),
        isStale: isStale(l, now: now),
        isLive: isLiveShare(l, now: now),
        place: placeOf?.call(l.lat, l.lng),
      ),
  ]);
}
