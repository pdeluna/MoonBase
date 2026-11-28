import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';

/// This device's media session. Throws, like `MediaStorage`: callers wrap
/// every method in `guard()`.
///
/// [connect] emits a connecting [CallSessionSnapshot] whose [CallSessionSnapshot.callId]
/// is the ticket's call id before any I/O, and completes only after a
/// connected snapshot has been emitted. Otherwise it throws. Slice 3's
/// adapter is tested against this.
///
/// [current] and [currentParticipants] are the latest values. [snapshots]
/// and [participants] emit those same values as they change, including the
/// snapshots [connect] is required to emit.
abstract class CallMediaSession {
  CallSessionSnapshot get current;

  Stream<CallSessionSnapshot> get snapshots;

  List<CallParticipant> get currentParticipants;

  Stream<List<CallParticipant>> get participants;

  Future<void> connect(CallTicket ticket);

  Future<void> setMicEnabled(bool enabled);

  Future<void> setSpeakerOn(bool on);

  Future<void> leave();
}
