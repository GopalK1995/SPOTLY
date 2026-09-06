import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotly/core/notifications/prefs_notification_prefs.dart';
import 'package:spotly/shared/repositories/notification_prefs.dart';

Future<NotificationPrefs> _prefs([
  Map<String, Object> initial = const {},
]) async {
  SharedPreferences.setMockInitialValues(initial);
  return PrefsNotificationPrefs(await SharedPreferences.getInstance());
}

void main() {
  test('milestones are on by default, nearby is off', () async {
    // Nearby costs a background-location permission, so it is opt-in (§22).
    // Milestones cost nothing and fire rarely.
    final prefs = await _prefs();
    expect(await prefs.isEnabled(NotificationChannel.milestones), isTrue);
    expect(await prefs.isEnabled(NotificationChannel.nearby), isFalse);
  });

  test('the two that need sync are off and stay off', () async {
    final prefs = await _prefs();
    expect(await prefs.isEnabled(NotificationChannel.friendDiscovery), isFalse);
    expect(await prefs.isEnabled(NotificationChannel.confirmation), isFalse);
  });

  test('a setting survives being read back', () async {
    final prefs = await _prefs();
    await prefs.setEnabled(NotificationChannel.nearby, true);
    expect(await prefs.isEnabled(NotificationChannel.nearby), isTrue);
  });

  test('a stored value beats the default', () async {
    // Definition of done item 7: a preference survives a restart, which for
    // shared_preferences means it is read back rather than re-defaulted.
    final prefs = await _prefs({'notify_milestones': false});
    expect(await prefs.isEnabled(NotificationChannel.milestones), isFalse);
  });

  test('every channel has a distinct key', () async {
    // Two channels sharing a key would make one switch move the other, which
    // is the kind of bug that looks like a UI glitch for weeks.
    final keys = NotificationChannel.values.map((c) => c.prefsKey).toSet();
    expect(keys, hasLength(NotificationChannel.values.length));
  });
}
