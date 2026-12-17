import 'package:moonbase_skeleton/core/ids.dart';

/// One "ask everyone to update" for a base. The doc id is [requesterUid].
class LocationRequest {
  const LocationRequest({
    required this.requesterUid,
    required this.requestedAt,
  });

  final UserId requesterUid;

  /// Server time of the ask.
  final DateTime requestedAt;
}
