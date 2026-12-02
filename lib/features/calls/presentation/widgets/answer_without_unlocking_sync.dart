import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/answer_without_unlocking_providers.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/ring_presenter_provider.dart';

/// Sends the on-device answer setting to the ring plugin when this mounts
/// and whenever that setting changes.
class AnswerWithoutUnlockingSync extends ConsumerStatefulWidget {
  const AnswerWithoutUnlockingSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AnswerWithoutUnlockingSync> createState() =>
      _AnswerWithoutUnlockingSyncState();
}

class _AnswerWithoutUnlockingSyncState
    extends ConsumerState<AnswerWithoutUnlockingSync> {
  bool? _sent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _queue(ref.read(answerWithoutUnlockingProvider));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(answerWithoutUnlockingProvider, (_, bool enabled) {
      _queue(enabled);
    });
    return widget.child;
  }

  void _queue(bool enabled) {
    if (_sent == enabled) return;
    _sent = enabled;
    unawaited(_send(enabled));
  }

  Future<void> _send(bool enabled) async {
    try {
      await ref.read(ringPresenterProvider).setAnswerWithoutUnlocking(enabled);
    } catch (error, stackTrace) {
      debugPrint('answer without unlocking failed: $error\n$stackTrace');
      if (_sent == enabled) _sent = null;
    }
  }
}
