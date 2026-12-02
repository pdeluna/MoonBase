import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';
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

  /// Stores the colours the incoming-call screen paints.
  Future<void> setAppearance(RingAppearance appearance);

  /// Stores whether a locked Accept answers without unlocking.
  Future<void> setAnswerWithoutUnlocking(bool enabled);

  /// The plugin's current locked-call claim, or null.
  Future<LockedCall?> readLockedCall();

  /// Clears the claim, window flags, and moves the task back when a claim
  /// exists. No-op when there is no claim.
  Future<void> endLockedCall();

  /// Asks the system to dismiss the keyguard for the current activity.
  Future<void> requestDismissKeyguard();

  /// Emits whenever the plugin's locked-call claim changes.
  Stream<LockedCall?> get lockedCallChanges;
}
