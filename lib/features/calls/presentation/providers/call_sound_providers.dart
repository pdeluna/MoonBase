import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/features/calls/data/call_sound_prefs.dart';

final callSoundsEnabledProvider =
    NotifierProvider<CallSoundsController, bool>(CallSoundsController.new);

class CallSoundsController extends Notifier<bool> {
  @override
  bool build() {
    return callSoundsEnabled(ref.watch(sharedPrefsProvider));
  }

  Future<void> set(bool enabled) async {
    state = enabled;
    await ref.read(sharedPrefsProvider).setBool(callSoundsEnabledKey, enabled);
  }
}
