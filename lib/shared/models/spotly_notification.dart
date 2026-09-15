/// One thing worth interrupting someone for.
///
/// Pure Dart, so feature code and tests can build one without the plugin.
///
/// **Carries no coordinate and no distance.** Positions are fuzzed ~150m
/// (§22), and a notification is not where the app starts claiming precision
/// it does not have — the same rule Phase 6's share card and nearby prompt
/// follow.
class SpotlyNotification {
  /// Stable per subject, so re-showing replaces rather than stacks: unlocking
  /// the same badge twice must not leave two notifications.
  final String id;

  final String title;
  final String body;

  /// Where tapping it goes, e.g. `/animal/a12`. Null means "just open".
  final String? route;

  const SpotlyNotification({
    required this.id,
    required this.title,
    required this.body,
    this.route,
  });
}
