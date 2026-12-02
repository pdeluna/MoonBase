import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/answer_without_unlocking_providers.dart';

/// On means a locked Accept joins with only the call screen over the lock screen.
class AnswerWithoutUnlockingSwitch extends ConsumerWidget {
  const AnswerWithoutUnlockingSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool enabled = ref.watch(answerWithoutUnlockingProvider);
    return SwitchListTile(
      key: const Key('answer-without-unlocking-switch'),
      secondary: const Icon(Icons.lock_open),
      title: const Text('Answer calls without unlocking'),
      value: enabled,
      onChanged: (bool value) {
        ref.read(answerWithoutUnlockingProvider.notifier).set(value);
      },
    );
  }
}
