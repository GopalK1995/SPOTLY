import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/notifications/milestone_watcher.dart';
import 'package:spotly/shared/models/earned_badge.dart';
import 'package:spotly/shared/repositories/notification_prefs.dart';

import 'fakes/fake_notification_prefs.dart';
import 'fakes/fake_notification_service.dart';

EarnedBadge _badge({
  String id = 'b-first-spot',
  String name = 'First Spot',
  int progress = 1,
  int target = 1,
  DateTime? earnedAt,
}) => EarnedBadge(
  id: id,
  name: name,
  description: 'Your first discovery.',
  icon: 'star',
  progress: progress,
  target: target,
  locked: false,
  earnedAt: earnedAt,
);

void main() {
  test('a newly earned badge notifies me', () async {
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );

    // Seed, then earn. The first call is always silent.
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 0)],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 1, earnedAt: DateTime(2026, 9, 6))],
    );

    expect(notifier.shown, hasLength(1));
    expect(notifier.shown.single.title, contains('First Spot'));
  });

  test("a friend's badge notifies nobody", () async {
    // §0's finding, in a test. Opening Arun's guide evaluates and stamps his
    // badges -- correct -- and must say nothing to me.
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );

    await watcher.check(
      userId: 'seed-u-arun',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 0)],
    );
    await watcher.check(
      userId: 'seed-u-arun',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 1, earnedAt: DateTime(2026, 9, 6))],
    );

    expect(notifier.shown, isEmpty);
  });

  test('a badge that was already earned notifies nothing', () async {
    // Otherwise every read of the collection re-announces everything.
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );

    final earned = _badge(progress: 1, earnedAt: DateTime(2026, 9, 1));
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [earned],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [earned],
    );

    expect(notifier.shown, isEmpty);
  });

  test('the first look is silent, however much is already earned', () async {
    // Opening the app must not announce a badge you earned last week.
    final notifier = FakeNotificationService();

    await MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    ).check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 1, earnedAt: DateTime(2026, 9, 1))],
    );

    expect(notifier.shown, isEmpty);
  });

  test('progress toward a badge notifies nothing', () async {
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );

    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(id: 'b-collector', progress: 3, target: 25)],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(id: 'b-collector', progress: 4, target: 25)],
    );

    expect(notifier.shown, isEmpty);
  });

  test('two badges at once are two notifications', () async {
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );

    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [
        _badge(id: 'b-first-spot', progress: 0),
        _badge(id: 'b-rare-find', name: 'Rare Find', progress: 0),
      ],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [
        _badge(id: 'b-first-spot', progress: 1, earnedAt: DateTime(2026, 9, 6)),
        _badge(
          id: 'b-rare-find',
          name: 'Rare Find',
          progress: 1,
          earnedAt: DateTime(2026, 9, 6),
        ),
      ],
    );

    expect(notifier.shown, hasLength(2));
    expect(
      notifier.shown.map((n) => n.id).toSet(),
      hasLength(2),
      reason: 'distinct ids, or the second replaces the first',
    );
  });

  test('nothing fires when the milestone switch is off', () async {
    final notifier = FakeNotificationService();
    final prefs = FakeNotificationPrefs()
      ..values[NotificationChannel.milestones] = false;

    final watcher = MilestoneWatcher(notifications: notifier, prefs: prefs);
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 0)],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 1, earnedAt: DateTime(2026, 9, 6))],
    );

    expect(notifier.shown, isEmpty);
  });

  test('the notification carries no coordinate', () async {
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 0)],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 1, earnedAt: DateTime(2026, 9, 6))],
    );

    final text = '${notifier.shown.single.title} ${notifier.shown.single.body}';
    expect(RegExp(r'-?\d{1,3}\.\d{4,}').hasMatch(text), isFalse);
  });
}
