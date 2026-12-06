import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/features/chat/data/reply_without_unlocking_prefs.dart';

final replyWithoutUnlockingProvider =
    NotifierProvider<ReplyWithoutUnlockingController, bool>(
  ReplyWithoutUnlockingController.new,
);

class ReplyWithoutUnlockingController extends Notifier<bool> {
  @override
  bool build() {
    return replyWithoutUnlocking(ref.watch(sharedPrefsProvider));
  }

  Future<void> set(bool enabled) async {
    state = enabled;
    await ref
        .read(sharedPrefsProvider)
        .setBool(replyWithoutUnlockingKey, enabled);
  }
}
