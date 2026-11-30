import 'package:moonbase_skeleton/features/calls/domain/entities/call.dart';

/// The live call for one scope, plus whether that read came from cache.
///
/// [call] is null when the scope has no live call. [fromCache] stays on the
/// feed so a staleness banner can read it without flattening [call] away
/// (same posture as `ChatFeed`).
class LiveCallFeed {
  const LiveCallFeed({required this.call, required this.fromCache});

  final Call? call;
  final bool fromCache;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LiveCallFeed &&
        other.call == call &&
        other.fromCache == fromCache;
  }

  @override
  int get hashCode => Object.hash(call, fromCache);

  @override
  String toString() => 'LiveCallFeed(call: $call, fromCache: $fromCache)';
}
