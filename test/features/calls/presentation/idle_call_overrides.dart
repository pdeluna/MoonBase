import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/either.dart';
import 'package:moonbase_skeleton/core/failure.dart';
import 'package:moonbase_skeleton/core/ids.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_scope.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_state.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/live_call_feed.dart';
import 'package:moonbase_skeleton/features/calls/domain/failures/call_failures.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_media_session.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/call_repository.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_providers.dart';

/// Lets a selected-base chat screen build without a real call stack.
/// The banner stays empty and the phone action is enabled.
List<Override> idleCallProviderOverrides() {
  return [
    callRepositoryProvider.overrideWithValue(_IdleCallRepository()),
    callMediaSessionProvider.overrideWithValue(_IdleCallMedia()),
  ];
}

class _IdleCallRepository implements CallRepository {
  @override
  Stream<LiveCallFeed> watchLiveCall(CallScope scope) => const Stream.empty();

  @override
  Future<Either<Failure, CallTicket>> joinCall(
    CallScope scope, {
    CallId? callId,
  }) async {
    return const Left(CallConnectFailure());
  }
}

class _IdleCallMedia implements CallMediaSession {
  @override
  CallSessionSnapshot get current =>
      const CallSessionSnapshot(state: CallSessionState.idle);

  @override
  List<CallParticipant> get currentParticipants => const [];

  @override
  Stream<CallSessionSnapshot> get snapshots => const Stream.empty();

  @override
  Stream<List<CallParticipant>> get participants => const Stream.empty();

  @override
  Future<void> connect(CallTicket ticket) async {}

  @override
  Future<void> leave() async {}

  @override
  Future<void> setMicEnabled(bool enabled) async {}

  @override
  Future<void> setSpeakerOn(bool on) async {}

  @override
  Future<void> setCameraEnabled(bool enabled) async {}

  @override
  Future<void> switchCamera() async {}
}
