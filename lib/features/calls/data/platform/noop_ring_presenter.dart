import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';

/// Drops every ring. Used on every platform other than Android.
class NoopRingPresenter implements RingPresenter {
  const NoopRingPresenter();

  @override
  Future<void> show(RingPayload ring) async {}

  @override
  Future<ShownRing?> current(String baseId, String callId) async => null;

  @override
  Future<void> cancel(RingCancelPayload cancel) async {}

  @override
  Future<void> showMissed({
    required String baseId,
    required String callId,
    required String callerName,
  }) async {}

  @override
  Future<PendingRingAccept?> readAndClearPendingAccept() async => null;

  @override
  Future<String?> readAndClearPendingBaseOpen() async => null;

  @override
  Stream<void> get pendingChanges => const Stream<void>.empty();

  @override
  Future<void> setAppearance(RingAppearance appearance) async {}

  @override
  Future<void> setAnswerWithoutUnlocking(bool enabled) async {}

  @override
  Future<LockedCall?> readLockedCall() async => null;

  @override
  Future<void> endLockedCall() async {}

  @override
  Future<void> requestDismissKeyguard() async {}

  @override
  Stream<LockedCall?> get lockedCallChanges =>
      const Stream<LockedCall?>.empty();
}
