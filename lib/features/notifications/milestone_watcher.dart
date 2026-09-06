import '../../shared/models/earned_badge.dart';
import '../../shared/models/spotly_notification.dart';
import '../../shared/repositories/notification_prefs.dart';
import '../../shared/repositories/notification_service.dart';

/// Turns "a badge just became earned" into one notification.
///
/// Takes both lists rather than reading a repository, so the rule is testable
/// without a database and the caller decides when a comparison is meaningful.
class MilestoneWatcher {
  final NotificationService notifications;
  final NotificationPrefs prefs;

  MilestoneWatcher({required this.notifications, required this.prefs});

  /// What was already earned, per user, since this app launch.
  ///
  /// The watcher remembers rather than the caller passing a `before` list.
  /// Reading a `FutureProvider`'s previous value during its own build is
  /// version-dependent and can throw before the first value exists; a map here
  /// is deterministic and testable.
  final _seen = <String, Set<String>>{};

  Future<void> check({
    required String userId,
    required String? signedInUserId,
    required List<EarnedBadge> badges,
  }) async {
    // The trap §0 found in real data: opening a friend's field guide
    // evaluates and stamps *their* badges, which is correct. Announcing it
    // would tell you that you earned something you did not.
    if (userId != signedInUserId) return;

    if (!await prefs.isEnabled(NotificationChannel.milestones)) return;

    final earnedNow = {
      for (final b in badges)
        if (b.earned) b.id,
    };

    // The first sighting of a user's badges seeds silently. Without this,
    // opening the app would announce every badge you have ever earned, every
    // launch -- which is precisely the over-notifying §21 forbids.
    final previous = _seen[userId];
    _seen[userId] = earnedNow;
    if (previous == null) return;

    for (final badge in badges) {
      if (!badge.earned || previous.contains(badge.id)) continue;
      await notifications.show(
        SpotlyNotification(
          // Per badge, so unlocking two at once shows two and re-checking the
          // same one replaces rather than stacks.
          id: 'milestone-${badge.id}',
          title: 'Badge earned — ${badge.name}',
          body: badge.description,
          route: '/profile',
        ),
      );
    }
  }
}
