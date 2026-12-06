import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/location_freshness.dart';
import 'package:moonbase_skeleton/features/location/domain/entities/member_location.dart';

/// Every location doc in one base, unfiltered and unsorted.
class LocationFeed {
  const LocationFeed({required this.locations, required this.freshness});

  final List<MemberLocation> locations;
  final LocationFreshness freshness;

  MemberLocation? locationOf(UserId uid) {
    for (final l in locations) {
      if (l.uid == uid) return l;
    }
    return null;
  }

  /// Whether [uid] is sharing in this base. The toggle reads this on the
  /// unfiltered feed, never on member-filtered rows (A5): the member list
  /// can fail to load while the feed still has cached data.
  bool isSharing(UserId uid) => locationOf(uid) != null;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LocationFeed &&
        other.freshness == freshness &&
        _listEquals(other.locations, locations);
  }

  @override
  int get hashCode => Object.hash(freshness, Object.hashAll(locations));
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
