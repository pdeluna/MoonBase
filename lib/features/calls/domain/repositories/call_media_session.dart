import 'package:moonbase_skeleton/features/calls/domain/entities/call_participant.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_session_snapshot.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/call_ticket.dart';

/// This device's media session. Throws, like `MediaStorage`: callers wrap
/// every method in `guard()`.
///
/// [connect] emits a connecting [CallSessionSnapshot] whose [CallSessionSnapshot.callId]
/// is the ticket's call id before any I/O, and completes only after a
/// connected snapshot has been emitted. On failure it emits an idle snapshot
/// before throwing. A connect superseded by [leave] completes without
/// emitting connected.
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

  /// Throws `CallEndedFailure` when the session is not in a call (anything
  /// other than connected or reconnecting).
  Future<void> setMicEnabled(bool enabled);

  /// Throws `CallEndedFailure` when the session is not in a call (anything
  /// other than connected or reconnecting).
  Future<void> setSpeakerOn(bool on);

  /// Turns this phone's camera on or off. Throws [CameraPermissionFailure]
  /// when the OS denies the camera, or [CallEndedFailure] outside a call.
  Future<void> setCameraEnabled(bool enabled);

  /// Flips between the front and back camera. No-op when the camera is off.
  /// Throws [CallEndedFailure] outside a call.
  Future<void> switchCamera();

  Future<void> leave();
}
