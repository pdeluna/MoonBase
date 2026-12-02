import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:moonbase_skeleton/core/di/providers.dart';
import 'package:moonbase_skeleton/features/calls/data/answer_without_unlocking_prefs.dart';

final answerWithoutUnlockingProvider =
    NotifierProvider<AnswerWithoutUnlockingController, bool>(
  AnswerWithoutUnlockingController.new,
);

class AnswerWithoutUnlockingController extends Notifier<bool> {
  @override
  bool build() {
    return answerWithoutUnlocking(ref.watch(sharedPrefsProvider));
  }

  Future<void> set(bool enabled) async {
    state = enabled;
    await ref
        .read(sharedPrefsProvider)
        .setBool(answerWithoutUnlockingKey, enabled);
  }
}
