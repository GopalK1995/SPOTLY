import 'package:spotly/shared/repositories/notification_prefs.dart';

/// In-memory preferences, seeded from each channel's own default so a test
/// that says nothing about a channel gets the shipping behaviour.
class FakeNotificationPrefs implements NotificationPrefs {
  final Map<NotificationChannel, bool> _values = {
    for (final c in NotificationChannel.values) c: c.defaultOn,
  };

  FakeNotificationPrefs([Map<NotificationChannel, bool> overrides = const {}]) {
    _values.addAll(overrides);
  }

  @override
  Future<bool> isEnabled(NotificationChannel channel) async =>
      _values[channel]!;

  @override
  Future<void> setEnabled(NotificationChannel channel, bool value) async =>
      _values[channel] = value;
}
