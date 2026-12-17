import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:moonbase_skeleton/core/di/providers.dart';

/// Device-local debug switches. Release builds keep [DeveloperSettings.off]
/// and do not read or write the preference.
@immutable
class DeveloperSettings {
  const DeveloperSettings({this.shortLiveLocation = false});

  static const off = DeveloperSettings();

  /// Live sharing uses the short timings (3 minutes still, updates every
  /// minute, 10-minute cap). Off uses the release timings.
  final bool shortLiveLocation;

  @override
  bool operator ==(Object other) =>
      other is DeveloperSettings &&
      other.shortLiveLocation == shortLiveLocation;

  @override
  int get hashCode => shortLiveLocation.hashCode;
}

/// SharedPreferences key for [DeveloperSettings.shortLiveLocation].
const String kDeveloperShortLiveLocationKey = 'developer.short_live_location';

/// Reads the stored flag. A release build ([debugMode] false) returns
/// [DeveloperSettings.off] without touching [prefs].
DeveloperSettings readDeveloperSettings(
  SharedPreferences prefs, {
  required bool debugMode,
}) {
  if (!debugMode) return DeveloperSettings.off;
  return DeveloperSettings(
    shortLiveLocation: prefs.getBool(kDeveloperShortLiveLocationKey) ?? false,
  );
}

/// Holds [DeveloperSettings] for this install.
class DeveloperSettingsController extends StateNotifier<DeveloperSettings> {
  DeveloperSettingsController({
    required SharedPreferences prefs,
    bool debugMode = kDebugMode,
  })  : _prefs = prefs,
        _debugMode = debugMode,
        super(readDeveloperSettings(prefs, debugMode: debugMode));

  final SharedPreferences _prefs;
  final bool _debugMode;

  /// Persists [on]. Does nothing in a release build, including no write.
  Future<void> setShortLiveLocation(bool on) async {
    if (!_debugMode) return;
    state = DeveloperSettings(shortLiveLocation: on);
    await _prefs.setBool(kDeveloperShortLiveLocationKey, on);
  }
}

final developerSettingsProvider =
    StateNotifierProvider<DeveloperSettingsController, DeveloperSettings>(
  (ref) => DeveloperSettingsController(prefs: ref.watch(sharedPrefsProvider)),
);
