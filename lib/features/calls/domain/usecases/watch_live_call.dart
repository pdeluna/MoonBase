import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_repository.dart';

/// Live call for one scope. A thin forward, like `StreamMessages`.
class WatchLiveCall {
  const WatchLiveCall(this.repo);

  final CallRepository repo;

  Stream<LiveCallFeed> call(CallScope scope) => repo.watchLiveCall(scope);
}
