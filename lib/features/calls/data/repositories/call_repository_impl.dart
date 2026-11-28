import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/call_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/call_functions_data_source.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_repository.dart';

/// Firestore feed plus the `joinCall` callable.
///
/// [CallScopeType] is switched exhaustively. A new scope does not compile
/// here until this repository handles it.
///
/// `joinCall` maps `failed-precondition` / `call-ended` to [CallEndedFailure]
/// before [mapException]. `FirebaseFunctionsException` extends
/// `FirebaseException`, so every other functions code takes the shared
/// Firebase mapping (`permission-denied` and `unauthenticated` both become
/// [PermissionDeniedFailure]).
class CallRepositoryImpl implements CallRepository {
  CallRepositoryImpl({
    required this.watch,
    required this.join,
  });

  final CallWatchDataSource watch;
  final CallJoinDataSource join;

  @override
  Stream<LiveCallFeed> watchLiveCall(CallScope scope) {
    switch (scope.type) {
      case CallScopeType.base:
        return watch
            .watchLiveCall(scope.id)
            .map(
              (batch) => LiveCallFeed(
                call: batch.call?.toEntity(),
                fromCache: batch.fromCache,
              ),
            )
            .transform(
              StreamTransformer<LiveCallFeed, LiveCallFeed>.fromHandlers(
                handleError: (error, stackTrace, sink) =>
                    sink.addError(mapException(error), stackTrace),
              ),
            );
    }
  }

  @override
  Future<Either<Failure, CallTicket>> joinCall(
    CallScope scope, {
    CallId? callId,
  }) {
    switch (scope.type) {
      case CallScopeType.base:
        return guardWithTimeout(() async {
          try {
            return await join.joinCall(
              baseId: scope.id,
              callId: callId?.value,
            );
          } on FirebaseFunctionsException catch (error) {
            if (error.code == 'failed-precondition' &&
                error.message == 'call-ended') {
              throw const CallEndedFailure();
            }
            rethrow;
          }
        });
    }
  }
}
