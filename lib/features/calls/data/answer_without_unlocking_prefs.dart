import 'package:shared_preferences/shared_preferences.dart';

/// Missing means a locked Accept answers without unlocking.
const String answerWithoutUnlockingKey = 'calls.answerWithoutUnlocking';

bool answerWithoutUnlocking(SharedPreferences prefs) {
  return prefs.getBool(answerWithoutUnlockingKey) ?? true;
}
