import 'package:shared_preferences/shared_preferences.dart';

/// Missing means a locked quick-reply asks for unlock (or shows status).
const String replyWithoutUnlockingKey = 'chat.replyWithoutUnlocking';

bool replyWithoutUnlocking(SharedPreferences prefs) {
  return prefs.getBool(replyWithoutUnlockingKey) ?? false;
}
