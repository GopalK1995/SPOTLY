import 'package:spotly/shared/repositories/notification_prefs.dart';

/// In-memory preferences, seeded from each channel's own default so a test
/// that says nothing about a channel gets the shipping behaviour.
class FakeNotificationPrefs implements NotificationPrefs {
  /// Public so a test can flip a channel after construction:
  /// `FakeNotificationPrefs()..values[NotificationChannel.nearby] = true`.
  final Map<NotificationChannel, bool> values = {
    for (final c in NotificationChannel.values) c: c.defaultOn,
  };

  FakeNotificationPrefs([Map<NotificationChannel, bool> overrides = const {}]) {
    values.addAll(overrides);
  }

  @override
  Future<bool> isEnabled(NotificationChannel channel) async =>
      values[channel]!;

  @override
  Future<void> setEnabled(NotificationChannel channel, bool value) async =>
      values[channel] = value;
}
