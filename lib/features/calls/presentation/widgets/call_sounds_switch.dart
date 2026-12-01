import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/features/calls/presentation/providers/call_sound_providers.dart';

/// On means this device plays a chime when someone joins or leaves a call.
class CallSoundsSwitch extends ConsumerWidget {
  const CallSoundsSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool enabled = ref.watch(callSoundsEnabledProvider);
    return SwitchListTile(
      key: const Key('call-sounds-switch'),
      secondary: const Icon(Icons.graphic_eq),
      title: const Text('Call sounds'),
      value: enabled,
      onChanged: (bool value) {
        ref.read(callSoundsEnabledProvider.notifier).set(value);
      },
    );
  }
}
