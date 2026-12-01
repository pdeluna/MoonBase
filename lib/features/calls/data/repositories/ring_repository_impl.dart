import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';

import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/ring_firestore_data_source.dart';
import 'package:moonbase_skeleton/features/calls/data/datasources/ring_functions_data_source.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/member_ring.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/ring_target_result.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_repository.dart';

/// Ring docs plus the `ringCall` callable.
///
/// `ringCall` maps three codes before [mapException]:
/// `failed-precondition` / `call-ended` to [CallEndedFailure],
/// `failed-precondition` / `not-a-ring-target` to [NotARingTargetFailure],
/// and `resource-exhausted` / `ring-all-cooldown` to [RingAllCooldownFailure].
/// `FirebaseFunctionsException` extends `FirebaseException`, so every other
/// code takes the shared Firebase mapping.
class RingRepositoryImpl implements RingRepository {
  RingRepositoryImpl({
    required this.watch,
    required this.ring,
  });

  final RingWatchDataSource watch;
  final RingCallDataSource ring;

  @override
  Stream<List<MemberRing>> watchRings(RingScope scope) {
    return watch
        .watchRings(baseId: scope.baseId.value, callId: scope.callId.value)
        .transform(
          StreamTransformer<List<MemberRing>, List<MemberRing>>.fromHandlers(
            handleError: (error, stackTrace, sink) =>
                sink.addError(mapException(error), stackTrace),
          ),
        );
  }

  @override
  Future<Either<Failure, List<RingTargetResult>>> ringMember({
    required RingScope scope,
    required UserId userId,
  }) {
    return _call(
      () => ring.ringMember(
        baseId: scope.baseId.value,
        callId: scope.callId.value,
        userId: userId.value,
      ),
    );
  }

  @override
  Future<Either<Failure, List<RingTargetResult>>> ringEveryone({
    required RingScope scope,
  }) {
    return _call(
      () => ring.ringEveryone(
        baseId: scope.baseId.value,
        callId: scope.callId.value,
      ),
    );
  }

  @override
  Future<Either<Failure, List<RingTargetResult>>> cancelRing({
    required RingScope scope,
    required UserId userId,
  }) {
    return _call(
      () => ring.cancelRing(
        baseId: scope.baseId.value,
        callId: scope.callId.value,
        userId: userId.value,
      ),
    );
  }

  Future<Either<Failure, List<RingTargetResult>>> _call(
    Future<List<RingTargetResult>> Function() run,
  ) {
    return guardWithTimeout(() async {
      try {
        return await run();
      } on FirebaseFunctionsException catch (error) {
        final mapped = _ringCallFailure(error);
        if (mapped != null) throw mapped;
        rethrow;
      }
    });
  }
}

Failure? _ringCallFailure(FirebaseFunctionsException error) {
  if (error.code == 'failed-precondition' && error.message == 'call-ended') {
    return const CallEndedFailure();
  }
  if (error.code == 'failed-precondition' &&
      error.message == 'not-a-ring-target') {
    return const NotARingTargetFailure();
  }
  if (error.code == 'resource-exhausted' &&
      error.message == 'ring-all-cooldown') {
    return const RingAllCooldownFailure();
  }
  return null;
}
