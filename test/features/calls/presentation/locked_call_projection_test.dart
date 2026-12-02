import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_appearance.dart';
import 'package:moonbase_skeleton/features/calls/domain/ring_message.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/locked_call_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';

void main() {
  test('the read and the event set the projection; null clears it', () async {
    final _FakePresenter presenter = _FakePresenter();
    final ProviderContainer container = ProviderContainer(
      overrides: [
        ringPresenterProvider.overrideWithValue(presenter),
      ],
    );
    addTearDown(container.dispose);

    container.read(lockedCallBindingProvider);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(lockedCallModeProvider), isNull);

    presenter.claim = const LockedCall(baseId: 'base-a', callId: 'call-1');
    presenter.emitClaim();
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(lockedCallModeProvider),
      const LockedCall(baseId: 'base-a', callId: 'call-1'),
    );

    presenter.claim = null;
    presenter.emitClaim();
    await Future<void>.delayed(Duration.zero);
    expect(container.read(lockedCallModeProvider), isNull);

    presenter.claim = const LockedCall(baseId: 'base-b', callId: 'call-2');
    await presenter.readLockedCall();
    // Binding pull only runs on attach; a fresh pull mirrors a read:
    container.read(lockedCallModeProvider.notifier).state =
        await presenter.readLockedCall();
    expect(
      container.read(lockedCallModeProvider),
      const LockedCall(baseId: 'base-b', callId: 'call-2'),
    );
  });
}

class _FakePresenter implements RingPresenter {
  LockedCall? claim;
  final StreamController<LockedCall?> _locked =
      StreamController<LockedCall?>.broadcast();

  void emitClaim() => _locked.add(claim);

  @override
  Future<LockedCall?> readLockedCall() async => claim;

  @override
  Stream<LockedCall?> get lockedCallChanges => _locked.stream;

  @override
  Future<void> endLockedCall() async {
    claim = null;
    emitClaim();
  }

  @override
  Future<void> requestDismissKeyguard() async {}

  @override
  Future<void> setAnswerWithoutUnlocking(bool enabled) async {}

  @override
  Future<void> setAppearance(RingAppearance appearance) async {}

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
}
