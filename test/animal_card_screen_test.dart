import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/animal/animal_card_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/animal_profile.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/models/species.dart';

import 'fakes/fake_animal_repository.dart';

// `photoUrl` is a non-nullable String and the asset is not on disk, so these
// tests exercise AnimalPhoto's fallback -- which is the path every seeded
// animal takes today.
final _bruno = Animal(
  id: 'a1',
  name: 'Bruno',
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: const GeoPoint(lat: 12.97, lng: 77.59),
  sightingCount: 2,
  lastSeenAt: DateTime(2026, 8, 29),
);

const _streetDog = Species(
  id: 's1',
  name: 'Street Dog',
  category: 'Mammal',
  rarity: RarityTier.common,
  icon: 'dog',
);

Sighting _sighting(String id, DateTime at, HealthObservation health) => Sighting(
  id: id,
  animalId: 'a1',
  userId: 'u-a',
  photoPath: null,
  location: const GeoPoint(lat: 12.97, lng: 77.59),
  health: health,
  note: null,
  observedAt: at,
);

AnimalProfile _profile({
  Species? species = _streetDog,
  List<String> characteristics = const ['Brown coat', 'Bent left ear'],
  List<JourneyEntry>? journey,
}) => AnimalProfile(
  animal: _bruno,
  species: species,
  journey:
      journey ??
      [
        JourneyEntry(
          sighting: _sighting(
            's1',
            DateTime(2026, 8, 23),
            HealthObservation.healthy,
          ),
          observerName: 'Krishna',
        ),
        JourneyEntry(
          sighting: _sighting(
            's2',
            DateTime(2026, 8, 25),
            HealthObservation.healthy,
          ),
          observerName: 'Arun',
        ),
      ],
  discovererCount: 2,
  observations: const {
    HealthObservation.healthy: 2,
    HealthObservation.needsAttention: 0,
    HealthObservation.injured: 0,
    HealthObservation.notSure: 0,
  },
  characteristics: characteristics,
);

Widget _app(AnimalProfile? profile) {
  final repo = FakeAnimalRepository(animals: [_bruno], species: [_streetDog]);
  if (profile != null) repo.profiles['a1'] = profile;
  return ProviderScope(
    overrides: [animalRepositoryProvider.overrideWithValue(repo)],
    child: const MaterialApp(home: AnimalCardScreen(animalId: 'a1')),
  );
}

/// Scrolls the card until [finder] is on screen.
///
/// The card is a ListView, so anything below the fold is not in the element
/// tree at all and `find.text` returns nothing. The journey sits under the
/// header, stats, characteristics and observation bars -- past 600dp on the
/// default test surface.
Future<void> _scrollTo(WidgetTester tester, Finder finder) =>
    tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable));

void main() {
  testWidgets('shows name, species and rarity', (tester) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('Street Dog'), findsOneWidget);
    expect(find.text('COMMON'), findsOneWidget);
  });

  testWidgets('the stats row reads sightings, discoverers and first spotted', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    expect(find.text('Sightings'), findsOneWidget);
    expect(find.text('Discoverers'), findsOneWidget);
    expect(find.text('First spotted'), findsOneWidget);
    expect(find.text('23 Aug'), findsOneWidget);
  });

  testWidgets('the count comes from the journey, not the animal row', (
    tester,
  ) async {
    // Bruno's row says 2. A journey of three must show 3 -- otherwise the card
    // is reading the field this phase spent two tasks retiring.
    await tester.pumpWidget(
      _app(
        _profile(
          journey: [
            for (var d = 23; d <= 25; d++)
              JourneyEntry(
                sighting: _sighting(
                  's$d',
                  DateTime(2026, 8, d),
                  HealthObservation.healthy,
                ),
                observerName: 'Krishna',
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: find.byType(Column), matching: find.text('3')),
      findsWidgets,
    );
  });

  testWidgets('characteristics render as bullets', (tester) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    expect(find.text('Brown coat'), findsOneWidget);
    expect(find.text('Bent left ear'), findsOneWidget);
  });

  testWidgets('an animal with no note omits the characteristics block', (
    tester,
  ) async {
    // An empty heading over nothing is worse than no heading at all.
    await tester.pumpWidget(_app(_profile(characteristics: const [])));
    await tester.pumpAndSettle();

    expect(find.text('CHARACTERISTICS'), findsNothing);
  });

  testWidgets('an unknown species does not take the card down', (tester) async {
    // `species` is nullable on the profile, and a seeded speciesId could be
    // dropped by a later migration.
    await tester.pumpWidget(_app(_profile(species: null)));
    await tester.pumpAndSettle();

    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('Species unknown'), findsOneWidget);
  });

  testWidgets('a missing animal shows a message, not a spinner forever', (
    tester,
  ) async {
    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();

    expect(find.textContaining('find this animal'), findsOneWidget);
  });

  testWidgets('a repository failure shows an error, not a blank card', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animalRepositoryProvider.overrideWithValue(ThrowingAnimalRepository()),
        ],
        child: const MaterialApp(home: AnimalCardScreen(animalId: 'a1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not load'), findsOneWidget);
  });

  testWidgets('the journey reads oldest first, with observer names', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text("BRUNO'S JOURNEY"));

    expect(find.text("BRUNO'S JOURNEY"), findsOneWidget);
    expect(find.textContaining('Krishna'), findsOneWidget);
    expect(find.textContaining('Arun'), findsOneWidget);

    // Order, not merely presence: the timeline is a history.
    final krishna = tester.getTopLeft(find.textContaining('Krishna')).dy;
    final arun = tester.getTopLeft(find.textContaining('Arun')).dy;
    expect(krishna, lessThan(arun));
  });

  testWidgets('observation counts render per state', (tester) async {
    await tester.pumpWidget(
      _app(
        AnimalProfile(
          animal: _bruno,
          species: _streetDog,
          journey: [
            JourneyEntry(
              sighting: _sighting(
                's1',
                DateTime(2026, 8, 23),
                HealthObservation.healthy,
              ),
              observerName: 'Krishna',
            ),
          ],
          discovererCount: 1,
          observations: const {
            HealthObservation.healthy: 8,
            HealthObservation.needsAttention: 7,
            HealthObservation.injured: 6,
            HealthObservation.notSure: 5,
          },
          characteristics: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Values chosen not to collide with the stats row above, so each match is
    // unambiguously the bar it belongs to.
    for (final n in ['8', '7', '6', '5']) {
      expect(find.text(n), findsOneWidget, reason: 'bar for $n');
    }
  });

  testWidgets('the disclaimer appears wherever health is shown', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    // Against the constant, not a copied string, so the widget and section 14's
    // exact wording cannot drift apart.
    expect(find.text(HealthObservation.disclaimer), findsOneWidget);
  });

  testWidgets('an animal with no sightings shows a prompt, not an empty box', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_profile(journey: const [])));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.textContaining('No sightings yet'));

    expect(find.textContaining('No sightings yet'), findsOneWidget);
  });
}
