/// The four notifications §21 asks for.
enum NotificationChannel {
  milestones('notify_milestones', true),
  nearby('notify_nearby', false),
  // Both need another person's data, which arrives with sync in Phase 8.
  // Present rather than absent so the settings screen can say what they wait
  // for — a feature that appears from nowhere two phases later is more
  // confusing than one that explains itself.
  friendDiscovery('notify_friend_discovery', false),
  confirmation('notify_confirmation', false);

  const NotificationChannel(this.prefsKey, this.defaultOn);

  final String prefsKey;
  final bool defaultOn;

  /// Whether this channel can fire at all yet.
  bool get available =>
      this == NotificationChannel.milestones ||
      this == NotificationChannel.nearby;
}

/// Which notifications the user wants.
///
/// Deliberately NOT stored in Drift, for the reason Phase 1 wrote down about
/// the onboarding flag: this is device-local state that will never sync, and
/// Phase 8's sync loop iterates `sync_state` to decide what to push. A row in
/// there would be a trap.
abstract interface class NotificationPrefs {
  Future<bool> isEnabled(NotificationChannel channel);
  Future<void> setEnabled(NotificationChannel channel, bool value);
}
