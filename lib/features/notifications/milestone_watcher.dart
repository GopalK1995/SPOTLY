import 'dart:async';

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

  final _celebrations = StreamController<EarnedBadge>.broadcast();

  /// Badges that just became earned, for the app to celebrate on screen.
  ///
  /// A second output of the SAME rule rather than a second rule. The
  /// notification and the celebration are two ways of saying one thing, and
  /// deriving them separately is how they end up disagreeing about what just
  /// happened -- in particular about whose badge it was.
  ///
  /// Broadcast because nothing may be listening: milestones can unlock while
  /// the app is backgrounded, and a single-subscription controller would
  /// buffer them and replay a pile of celebrations on return.
  Stream<EarnedBadge> get celebrations => _celebrations.stream;

  void dispose() => _celebrations.close();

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

      // Emitted before the notification is posted, so a slow or failing
      // platform channel cannot delay what the user is looking at.
      if (!_celebrations.isClosed) _celebrations.add(badge);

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
