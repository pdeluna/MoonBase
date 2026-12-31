import 'package:shared_preferences/shared_preferences.dart';

/// Holds the name of this phone's dice colour. Missing means the default.
const String diceColourKey = 'chat.diceColour';

String? savedDiceColour(SharedPreferences prefs) {
  return prefs.getString(diceColourKey);
}
