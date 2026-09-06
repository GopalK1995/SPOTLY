import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/notifications/notification_providers.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/discoveries/collection_providers.dart';
import 'package:spotly/features/discoveries/discoveries_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/earned_badge.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/species.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/collection_repository.dart';

import 'fakes/fake_notification_prefs.dart';
import 'fakes/fake_notification_service.dart';
import 'fakes/fake_animal_repository.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_collection_repository.dart';

Animal _animal(String id, String name) => Animal(
  id: id,
  name: name,
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: const GeoPoint(lat: 12.9, lng: 77.5),
  sightingCount: 0,
  lastSeenAt: DateTime(2026, 9, 1),
);

const _streetDog = Species(
  id: 's1',
  name: 'Street Dog',
  category: 'Mammal',
  rarity: RarityTier.common,
  icon: 'dog',
  groupName: 'Dog',
);

CollectionSummary _summary({
  List<Shelf> shelves = const [],
  int speciesCollected = 0,
  List<String> places = const [],
}) => CollectionSummary(
  shelves: shelves,
  speciesCollected: speciesCollected,
  speciesTotal: 17,
  rarity: {for (final t in RarityTier.values) t: 0},
  places: places,
);

/// Takes the interface, so the working fake and the throwing one both fit.
Widget _app(CollectionRepository repo) => ProviderScope(
  overrides: [
    collectionRepositoryProvider.overrideWithValue(repo),
    // badgesProvider runs the milestone watcher as a side effect (Phase 7),
    // and the notification providers throw when unoverridden on purpose, so
    // that a screen silently doing nothing cannot pass for working.
    notificationServiceProvider.overrideWithValue(FakeNotificationService()),
    notificationPrefsProvider.overrideWithValue(FakeNotificationPrefs()),
    // The shelf cards resolve their rarity ring through the species list.
    animalRepositoryProvider.overrideWithValue(
      FakeAnimalRepository(species: const [_streetDog]),
    ),
    authRepositoryProvider.overrideWithValue(
      FakeAuthRepository(
        initialUser: SpotlyUser(
          id: 'u-me',
          displayName: 'Krishna',
          createdAt: DateTime(2026, 8, 1),
        ),
      ),
    ),
  ],
  child: const MaterialApp(home: DiscoveriesScreen()),
);

void main() {
  testWidgets('an empty collection points at the camera, not an error', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeCollectionRepository()));
    await tester.pumpAndSettle();

    expect(find.textContaining('Spot your first'), findsOneWidget);
    // The stats stay visible at zero: starting at zero is the design, and
    // hiding them would make an empty guide look broken.
    expect(find.text('Discovered'), findsOneWidget);
  });

  testWidgets('the stats row reads discovered, species and areas', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        FakeCollectionRepository(
          result: _summary(
            shelves: [
              Shelf(name: 'Dog', animals: [_animal('a1', 'Bruno')]),
              Shelf(name: 'Bird', animals: [_animal('a2', 'Kiwi')]),
            ],
            speciesCollected: 2,
            places: const ['Basavanagudi', 'Jayanagar', 'Indiranagar'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Discovered'), findsOneWidget);
    expect(find.text('Species'), findsOneWidget);
    expect(find.text('Areas'), findsOneWidget);
    expect(find.text('3'), findsOneWidget); // areas
    expect(find.textContaining('of 17'), findsOneWidget);
  });

  testWidgets('shelves render with their names and animals', (tester) async {
    await tester.pumpWidget(
      _app(
        FakeCollectionRepository(
          result: _summary(
            shelves: [
              Shelf(
                name: 'Dog',
                animals: [_animal('a1', 'Bruno'), _animal('a2', 'Moti')],
              ),
              Shelf(name: 'Bird', animals: [_animal('a3', 'Kiwi')]),
            ],
            speciesCollected: 2,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dog'), findsOneWidget);
    expect(find.text('Bird'), findsOneWidget);
    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('Moti'), findsOneWidget);
    expect(find.text('Kiwi'), findsOneWidget);
  });

  testWidgets('an empty collection shows no shelves at all', (tester) async {
    // Not "shelves with nothing on them" -- a Dog shelf you have never filled
    // is noise, and §18 wants a field guide rather than a checklist.
    await tester.pumpWidget(_app(FakeCollectionRepository()));
    await tester.pumpAndSettle();

    expect(find.text('Dog'), findsNothing);
    expect(find.text('Bird'), findsNothing);
  });

  testWidgets('a repository failure shows an error, not a blank guide', (
    tester,
  ) async {
    await tester.pumpWidget(_app(ThrowingCollectionRepository()));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not load'), findsOneWidget);
  });

  testWidgets('the badge wall shows earned and locked differently', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        FakeCollectionRepository(
          result: _summary(
            shelves: [
              Shelf(name: 'Dog', animals: [_animal('a1', 'Bruno')]),
            ],
            speciesCollected: 1,
          ),
          badges: [
            EarnedBadge(
              id: 'b-first-spot',
              name: 'First Spot',
              description: 'Your first discovery.',
              icon: 'star',
              progress: 1,
              target: 1,
              locked: false,
              earnedAt: DateTime(2026, 9, 6),
            ),
            const EarnedBadge(
              id: 'b-collector',
              name: 'Collector',
              description: '25 discoveries.',
              icon: 'collection',
              progress: 1,
              target: 25,
              locked: false,
            ),
            const EarnedBadge(
              id: 'b-friend-finder',
              name: 'Friend Finder',
              description: '10 friend discoveries confirmed.',
              icon: 'people',
              progress: 0,
              target: 10,
              locked: true,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('BADGES'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('First Spot'), findsOneWidget);
    expect(find.text('Earned 6 Sep'), findsOneWidget);

    // Unearned shows a target to aim at.
    expect(find.text('1/25'), findsOneWidget);

    // Locked says why, and shows no bar to be stuck at.
    expect(find.text('Coming with Friends'), findsOneWidget);
    expect(find.text('0/10'), findsNothing);
  });
}
