import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/repositories/notification_prefs.dart';

/// Stores each channel's switch in [SharedPreferences].
///
/// Takes an already-resolved [SharedPreferences] rather than calling
/// `getInstance()` itself, exactly as [PrefsOnboardingState] does, so `main()`
/// loads it once and tests can inject initial values.
class PrefsNotificationPrefs implements NotificationPrefs {
  final SharedPreferences _prefs;
  const PrefsNotificationPrefs(this._prefs);

  @override
  Future<bool> isEnabled(NotificationChannel channel) async =>
      _prefs.getBool(channel.prefsKey) ?? channel.defaultOn;

  @override
  Future<void> setEnabled(NotificationChannel channel, bool value) async =>
      _prefs.setBool(channel.prefsKey, value);
}
