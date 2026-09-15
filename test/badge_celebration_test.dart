import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/discoveries/collection_providers.dart';
import 'package:spotly/features/discoveries/widgets/badge_celebration.dart';
import 'package:spotly/features/discoveries/widgets/badge_celebration_host.dart';
import 'package:spotly/features/notifications/milestone_watcher.dart';
import 'package:spotly/features/notifications/notification_providers.dart';
import 'package:spotly/shared/models/earned_badge.dart';

import 'fakes/fake_notification_prefs.dart';
import 'fakes/fake_notification_service.dart';

EarnedBadge _badge({
  String id = 'b-first-spot',
  String name = 'First Spot',
  int progress = 1,
}) => EarnedBadge(
  id: id,
  name: name,
  description: 'Your first discovery.',
  icon: 'star',
  progress: progress,
  target: 1,
  locked: false,
  earnedAt: progress >= 1 ? DateTime(2026, 9, 15) : null,
);

late MilestoneWatcher watcher;

Widget _app() {
  final container = ProviderContainer(
    overrides: [
      notificationServiceProvider.overrideWithValue(FakeNotificationService()),
      notificationPrefsProvider.overrideWithValue(FakeNotificationPrefs()),
    ],
  );
  watcher = container.read(milestoneWatcherProvider);
  return UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(
      home: BadgeCelebrationHost(child: Scaffold(body: Text('the app'))),
    ),
  );
}

/// Seeds the watcher silently, then earns [badges].
Future<void> _earn(
  WidgetTester tester,
  List<EarnedBadge> badges, {
  String userId = 'u-me',
}) async {
  await watcher.check(
    userId: userId,
    signedInUserId: 'u-me',
    badges: [
      for (final b in badges) _badge(id: b.id, name: b.name, progress: 0),
    ],
  );
  await watcher.check(userId: userId, signedInUserId: 'u-me', badges: badges);
  await tester.pump();
}

void main() {
  testWidgets('the app renders normally with nothing to celebrate', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('the app'), findsOneWidget);
    expect(find.byType(BadgeCelebration), findsNothing);
  });

  testWidgets('earning a badge takes the screen', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _earn(tester, [_badge()]);
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(BadgeCelebration), findsOneWidget);
    expect(find.text('First Spot'), findsOneWidget);
    expect(find.text('You earned a badge!'), findsOneWidget);
    // The screen underneath is still there: this is something happening ON
    // your app, not a different page.
    expect(find.text('the app'), findsOneWidget);

    await tester.pumpAndSettle();
  });

  testWidgets("a friend's badge is never celebrated", (tester) async {
    // Phase 7's trap, in a second place. Opening Arun's guide evaluates and
    // stamps his badges, which is correct, and must not throw confetti at me.
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _earn(tester, [_badge()], userId: 'seed-u-arun');
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(BadgeCelebration), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('tapping anywhere dismisses it, not only the button', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _earn(tester, [_badge()]);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(BadgeCelebration), findsOneWidget);

    // The very top of the overlay, far from the button.
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();

    expect(find.byType(BadgeCelebration), findsNothing);
  });

  testWidgets('the button dismisses it too', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _earn(tester, [_badge()]);
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('Nice'));
    await tester.pumpAndSettle();

    expect(find.byType(BadgeCelebration), findsNothing);
  });

  testWidgets('two badges at once queue and drain in order', (tester) async {
    // Two thresholds can cross on one sighting. The second replacing the first
    // mid-animation would mean the user never learns they earned it.
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _earn(tester, [
      _badge(),
      _badge(id: 'b-rare-find', name: 'Rare Find'),
    ]);
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('First Spot'), findsOneWidget);
    expect(find.text('Rare Find'), findsNothing);

    await tester.tap(find.text('Nice'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Rare Find'), findsOneWidget);
    expect(find.text('First Spot'), findsNothing);

    await tester.tap(find.text('Nice'));
    await tester.pumpAndSettle();
    expect(find.byType(BadgeCelebration), findsNothing);
  });

  testWidgets('the same badge is never celebrated twice', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _earn(tester, [_badge()]);
    await tester.pump(const Duration(milliseconds: 600));

    // A second evaluation of an already-earned badge, which is what every
    // later screen visit produces.
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge()],
    );
    await tester.pump();

    await tester.tap(find.text('Nice'));
    await tester.pumpAndSettle();

    expect(find.byType(BadgeCelebration), findsNothing);
  });
}
