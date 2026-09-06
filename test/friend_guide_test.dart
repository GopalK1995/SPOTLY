import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/discoveries/collection_providers.dart';
import 'package:spotly/features/discoveries/discoveries_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/features/friends/friend_providers.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/earned_badge.dart';
import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/collection_repository.dart';

import 'fakes/fake_animal_repository.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_friend_repository.dart';

Animal _animal(String id, String name) => Animal(
  id: id,
  name: name,
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: const GeoPoint(lat: 12.9, lng: 77.5),
  sightingCount: 0,
  lastSeenAt: DateTime(2026, 9, 1),
);

CollectionSummary _guide(List<Animal> animals) => CollectionSummary(
  shelves: animals.isEmpty ? const [] : [Shelf(name: 'Dog', animals: animals)],
  speciesCollected: animals.isEmpty ? 0 : 1,
  speciesTotal: 17,
  rarity: {for (final t in RarityTier.values) t: 0},
  places: const [],
);

/// Answers differently per user, which is the whole point of the refactor.
class PerUserCollectionRepository implements CollectionRepository {
  final Map<String, CollectionSummary> guides;
  PerUserCollectionRepository(this.guides);

  @override
  Future<CollectionSummary> summary(String userId) async =>
      guides[userId] ?? _guide(const []);

  @override
  Future<List<EarnedBadge>> badges(String userId) async => const [];
}

final _arun = SpotlyUser(
  id: 'seed-u-arun',
  displayName: 'Arun',
  createdAt: DateTime(2026, 8, 1),
);

Widget _app({String? viewing}) => ProviderScope(
  overrides: [
    collectionRepositoryProvider.overrideWithValue(
      PerUserCollectionRepository({
        'u-me': _guide([_animal('a-mine', 'Shadow')]),
        'seed-u-arun': _guide([_animal('a-theirs', 'Kiwi')]),
      }),
    ),
    animalRepositoryProvider.overrideWithValue(FakeAnimalRepository()),
    friendRepositoryProvider.overrideWithValue(
      FakeFriendRepository(
        friends: [
          Friend(id: 'f1', user: _arun, since: DateTime(2026, 9, 1)),
        ],
      ),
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
  child: MaterialApp(home: DiscoveriesScreen(userId: viewing)),
);

void main() {
  testWidgets('with no user id, the guide is mine', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Shadow'), findsOneWidget);
    expect(find.text('Kiwi'), findsNothing);
  });

  testWidgets('with a friend id, the guide is theirs', (tester) async {
    await tester.pumpWidget(_app(viewing: 'seed-u-arun'));
    await tester.pumpAndSettle();

    expect(find.text('Kiwi'), findsOneWidget);
    expect(
      find.text('Shadow'),
      findsNothing,
      reason: 'a friend guide must not show my animals',
    );
  });

  testWidgets("a friend's guide is titled with their name", (tester) async {
    // Pushed rather than a tab, so it needs a bar saying whose guide this is.
    //
    // The bar, not the back button: a back button only appears when the
    // navigator can pop, which is Flutter's behaviour rather than this
    // screen's, and asserting it here would test the framework.
    await tester.pumpWidget(_app(viewing: 'seed-u-arun'));
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('Arun'), findsOneWidget);
  });

  testWidgets('my own guide is a tab, so it has no bar', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsNothing);
  });

  testWidgets("a friend's guide does not invite them to use my camera", (
    tester,
  ) async {
    // "Spot your first animal to start your field guide" is addressed to the
    // reader. On someone else's empty guide it is nonsense.
    await tester.pumpWidget(_app(viewing: 'seed-u-nobody'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Spot your first'), findsNothing);
    expect(find.textContaining('not added'), findsOneWidget);
  });
}
