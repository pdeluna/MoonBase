import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';

abstract class CallRepository {
  /// The live call for [scope], including a cache flag.
  Stream<LiveCallFeed> watchLiveCall(CallScope scope);

  /// Asks the server for a ticket. [callId] joins that call; omitted starts
  /// or rejoins the scope's live call.
  Future<Either<Failure, CallTicket>> joinCall(
    CallScope scope, {
    CallId? callId,
  });
}
