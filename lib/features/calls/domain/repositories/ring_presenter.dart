import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';

/// Posts and clears ring notifications, and reads a launch the user chose.
abstract class RingPresenter {
  Future<void> show(RingPayload ring);

  Future<ShownRing?> current(String baseId, String callId);

  Future<void> cancel(RingCancelPayload cancel);

  Future<void> showMissed({
    required String baseId,
    required String callId,
    required String callerName,
  });

  Future<PendingRingAccept?> readAndClearPendingAccept();

  Future<String?> readAndClearPendingBaseOpen();

  /// Fires when a launch intent has been recorded. The payload is read
  /// with [readAndClearPendingAccept] or [readAndClearPendingBaseOpen].
  Stream<void> get pendingChanges;
}
