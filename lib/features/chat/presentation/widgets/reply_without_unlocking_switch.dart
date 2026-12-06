import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/chat/presentation/providers/reply_without_unlocking_providers.dart';

/// On means a locked quick-reply may send without asking for unlock first.
class ReplyWithoutUnlockingSwitch extends ConsumerWidget {
  const ReplyWithoutUnlockingSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool enabled = ref.watch(replyWithoutUnlockingProvider);
    return SwitchListTile(
      key: const Key('reply-without-unlocking-switch'),
      secondary: const Icon(Icons.reply),
      title: const Text('Reply to messages without unlocking'),
      value: enabled,
      onChanged: (bool value) {
        ref.read(replyWithoutUnlockingProvider.notifier).set(value);
      },
    );
  }
}
