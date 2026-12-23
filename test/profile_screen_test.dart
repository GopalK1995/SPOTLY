import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/progress/progress_providers.dart';

import 'fakes/fake_progress_repository.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/discoveries/collection_providers.dart';
import 'package:spotly/features/notifications/notification_providers.dart';
import 'package:spotly/features/profile/profile_screen.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/earned_badge.dart';
import 'package:spotly/shared/models/spotly_user.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_collection_repository.dart';
import 'fakes/fake_notification_prefs.dart';
import 'fakes/fake_notification_service.dart';

final _me = SpotlyUser(
  id: 'u-me',
  displayName: 'Krishna',
  createdAt: DateTime(2026, 3, 14),
);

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
  earnedAt: progress >= 1 ? DateTime(2026, 4, 2) : null,
);

Animal _animal(int i) => Animal(
  id: 'a$i',
  name: 'Animal $i',
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: const GeoPoint(lat: 12.97, lng: 77.59),
  sightingCount: 1,
  lastSeenAt: DateTime(2026, 9, 1),
);

/// Seven discoveries across three places.
///
/// Built rather than declared: `discovered` and `areasExplored` are derived
/// from `shelves` and `places`, so a fixture that set them directly would be
/// asserting against numbers the app never computes.
CollectionSummary _summary() => CollectionSummary(
  shelves: [
    Shelf(name: 'Dog', animals: [for (var i = 1; i <= 7; i++) _animal(i)]),
  ],
  speciesCollected: 4,
  speciesTotal: 18,
  rarity: {for (final t in RarityTier.values) t: 0},
  places: const ['Jayanagar', 'Indiranagar', 'Koramangala'],
);

Widget _app({
  bool signedOut = false,
  List<EarnedBadge> badges = const [],
  FakeAuthRepository? auth,
  FakeProgressRepository? progress0,
}) {
  final user = signedOut ? null : _me;
  final progress = progress0 ?? FakeProgressRepository();
  final repo = FakeCollectionRepository(result: _summary(), badges: badges);
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(
        auth ?? FakeAuthRepository(initialUser: user),
      ),
      collectionRepositoryProvider.overrideWithValue(repo),
      progressRepositoryProvider.overrideWithValue(progress),
      // badgesProvider runs the milestone watcher as a side effect.
      notificationServiceProvider.overrideWithValue(FakeNotificationService()),
      notificationPrefsProvider.overrideWithValue(FakeNotificationPrefs()),
    ],
    child: const MaterialApp(home: ProfileScreen()),
  );
}

void main() {
  testWidgets('shows who you are and since when', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Krishna'), findsOneWidget);
    // From createdAt, not from today: a profile that says "since September"
    // to someone who joined in March is worse than saying nothing.
    expect(find.textContaining('March 2026'), findsOneWidget);
  });

  testWidgets('falls back to an initial when there is no photo', (
    tester,
  ) async {
    // Every seeded user has a null photoUrl, so this is the common path, not
    // the edge case.
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('K'), findsOneWidget);
  });

  testWidgets('the statistics come from the summary', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('7'), findsOneWidget, reason: 'discoveries');
    expect(find.text('4'), findsOneWidget, reason: 'species collected');
    expect(find.text('of 18'), findsOneWidget, reason: 'species total');
    expect(find.text('3'), findsOneWidget, reason: 'areas explored');
  });

  testWidgets('the badge wall is here now', (tester) async {
    // It moved off Discoveries in Phase 7. Profile can only ever show your
    // own, which is exactly what a badge wall is.
    await tester.pumpWidget(_app(badges: [_badge()]));
    await tester.pumpAndSettle();

    expect(find.text('BADGES'), findsOneWidget);
    expect(find.text('First Spot'), findsOneWidget);
  });

  testWidgets('notifications and privacy are reachable', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Privacy'), findsOneWidget);
  });

  testWidgets('sign out asks before it acts', (tester) async {
    // Not destructive, but this device holds discoveries that exist nowhere
    // else until Phase 8 syncs them. A stray tap should not end the session.
    final auth = FakeAuthRepository(initialUser: _me);
    await tester.pumpWidget(_app(auth: auth));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();

    expect(auth.signOutCalls, 0, reason: 'the dialog has not been answered');
    expect(find.textContaining('Sign out of Spotly?'), findsOneWidget);
  });

  testWidgets('cancelling the dialog signs nobody out', (tester) async {
    final auth = FakeAuthRepository(initialUser: _me);
    await tester.pumpWidget(_app(auth: auth));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(auth.signOutCalls, 0);
  });

  testWidgets('confirming signs out exactly once', (tester) async {
    final auth = FakeAuthRepository(initialUser: _me);
    await tester.pumpWidget(_app(auth: auth));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    // The dialog's own button, not the row behind it.
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Sign out'),
      ),
    );
    await tester.pumpAndSettle();

    expect(auth.signOutCalls, 1);
  });

  testWidgets('a signed-out profile shows a message, not a crash', (
    tester,
  ) async {
    // collectionSummaryProvider is a family and cannot be watched without a
    // key, so the null user has to be handled before the watch.
    await tester.pumpWidget(_app(signedOut: true));
    await tester.pumpAndSettle();

    expect(find.textContaining('Sign in'), findsOneWidget);
  });
}
