import 'package:shared_preferences/shared_preferences.dart';

/// Missing means call sounds are on.
const String callSoundsEnabledKey = 'calls.soundsEnabled';

bool callSoundsEnabled(SharedPreferences prefs) {
  return prefs.getBool(callSoundsEnabledKey) ?? true;
}
