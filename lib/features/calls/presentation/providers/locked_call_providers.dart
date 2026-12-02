import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/calls/domain/entities/locked_call.dart';
import 'package:moonbase_skeleton/features/calls/domain/repositories/ring_presenter.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';

/// Projection of the plugin's locked-call claim. Updated only from
/// [RingPresenter.readLockedCall] and [RingPresenter.lockedCallChanges].
final lockedCallModeProvider = StateProvider<LockedCall?>((ref) => null);

/// Keeps [lockedCallModeProvider] aligned with the plugin.
final lockedCallBindingProvider = Provider<void>((ref) {
  final RingPresenter presenter = ref.watch(ringPresenterProvider);

  Future<void> pull() async {
    try {
      final LockedCall? claim = await presenter.readLockedCall();
      ref.read(lockedCallModeProvider.notifier).state = claim;
    } catch (_) {
      // Leave the last known projection; the next event or read may recover.
    }
  }

  final StreamSubscription<LockedCall?> changes =
      presenter.lockedCallChanges.listen((LockedCall? claim) {
    ref.read(lockedCallModeProvider.notifier).state = claim;
  });
  unawaited(pull());
  ref.onDispose(() {
    unawaited(changes.cancel());
  });
});
