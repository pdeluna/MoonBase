import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/error_mapper.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/core/usecase.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_repository.dart';

class JoinCallParams {
  const JoinCallParams({required this.scope, this.callId});

  final CallScope scope;
  final CallId? callId;
}

/// Gets a ticket, then connects the media session with it.
///
/// A [Left] from the repository is returned as-is and [CallMediaSession.connect]
/// is not called. A throw from connect becomes the mapped [Failure].
class JoinCall implements UseCase<CallTicket, JoinCallParams> {
  const JoinCall(this.repo, this.media);

  final CallRepository repo;
  final CallMediaSession media;

  @override
  Future<Either<Failure, CallTicket>> call(JoinCallParams params) async {
    final joined = await repo.joinCall(params.scope, callId: params.callId);
    switch (joined) {
      case Left(:final value):
        return Left(value);
      case Right(:final value):
        final connected = await guard(() => media.connect(value));
        return connected.map((_) => value);
    }
  }
}
