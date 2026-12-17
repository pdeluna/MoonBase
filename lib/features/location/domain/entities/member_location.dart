import 'package:flutter/foundation.dart';
import 'package:moonbase_skeleton/core/ids.dart';

/// A member's last shared location in one base:
/// `bases/{baseId}/locations/{uid}`. The doc existing is the opt-in.
@immutable
class MemberLocation {
  const MemberLocation({
    required this.uid,
    required this.lat,
    required this.lng,
    required this.accuracyM,
    required this.capturedAt,
    this.liveUntil,
  });

  final UserId uid;
  final double lat;
  final double lng;
  final double accuracyM;

  /// When the sharer's phone took the reading, in UTC.
  final DateTime capturedAt;

  /// When live sharing ends, in UTC. Absent when this share is not live.
  final DateTime? liveUntil;

  @override
  bool operator ==(Object other) =>
      other is MemberLocation &&
      other.uid == uid &&
      other.lat == lat &&
      other.lng == lng &&
      other.accuracyM == accuracyM &&
      other.capturedAt == capturedAt &&
      other.liveUntil == liveUntil;

  @override
  int get hashCode =>
      Object.hash(uid, lat, lng, accuracyM, capturedAt, liveUntil);
}
