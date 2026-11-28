import 'package:moonbase_skeleton/features/calls/data/models/call_model.dart';

/// One live-call snapshot, plus whether it came from cache.
///
/// Firebase `SnapshotMetadata` stays in the Firestore data source.
/// [fromCache] is `snap.metadata.isFromCache` alone — do not AND
/// `hasPendingWrites` (same rule as the calendar event batch).
///
/// [call] is null when the query is empty or the only doc is unreadable.
class LiveCallBatch {
  const LiveCallBatch({required this.call, required this.fromCache});

  final CallModel? call;
  final bool fromCache;
}
