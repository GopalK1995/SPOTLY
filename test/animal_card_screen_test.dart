import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/animal/animal_card_screen.dart';
import 'package:spotly/features/animal/widgets/journey_timeline.dart';
import 'package:spotly/features/animal/widgets/observation_bars.dart';
import 'package:spotly/features/animal/widgets/specimen_card.dart';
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

Sighting _sighting(String id, DateTime at, HealthObservation health) =>
    Sighting(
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

Widget _app(AnimalProfile? profile, {double topInset = 0}) {
  final repo = FakeAnimalRepository(animals: [_bruno], species: [_streetDog]);
  if (profile != null) repo.profiles['a1'] = profile;
  return ProviderScope(
    overrides: [animalRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(
      // Below MaterialApp on purpose. MaterialApp builds its own MediaQuery
      // from the test view, so an inset wrapped around it is silently
      // discarded -- which is exactly how the first version of the status bar
      // test came to pass against the bug it was written to catch.
      home: MediaQuery(
        data: MediaQueryData(padding: EdgeInsets.only(top: topInset)),
        child: const AnimalCardScreen(animalId: 'a1'),
      ),
    ),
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

    // Upper case because the card prints the name as a badge, not a caption.
    // Scoped to the card so a stray match elsewhere cannot satisfy this.
    Finder onCard(Finder f) =>
        find.descendant(of: find.byType(SpecimenCard), matching: f);

    expect(onCard(find.text('BRUNO')), findsOneWidget);
    expect(onCard(find.text('Street Dog')), findsOneWidget);
    expect(onCard(find.text('COMMON')), findsOneWidget);
  });

  testWidgets('the stats row reads sightings and discoverers', (tester) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Sightings'));

    expect(find.text('Sightings'), findsOneWidget);
    expect(find.text('Discoverers'), findsOneWidget);
  });

  testWidgets('first spotted reads off the card face, dated and attributed', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    // One row rather than a date beside a name: the card reads as a sentence.
    expect(
      find.descendant(
        of: find.byType(SpecimenCard),
        matching: find.text('23 Aug, by Krishna'),
      ),
      findsOneWidget,
    );
    expect(find.text('FIRST SPOTTED'), findsOneWidget);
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
    await _scrollTo(tester, find.text('Sightings'));

    expect(
      find.descendant(of: find.byType(Column), matching: find.text('3')),
      findsWidgets,
    );
  });

  testWidgets("characteristics read as the card's marks row", (tester) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(SpecimenCard),
        matching: find.text('Brown coat, Bent left ear'),
      ),
      findsOneWidget,
    );
    expect(find.text('MARKS'), findsOneWidget);
  });

  testWidgets('an animal with no note omits the marks row', (tester) async {
    // An empty label over nothing is worse than no label at all: on a card
    // face a blank row reads as a defect rather than as absence.
    await tester.pumpWidget(_app(_profile(characteristics: const [])));
    await tester.pumpAndSettle();

    expect(find.text('MARKS'), findsNothing);
  });

  testWidgets('an unknown species does not take the card down', (tester) async {
    // `species` is nullable on the profile, and a seeded speciesId could be
    // dropped by a later migration.
    await tester.pumpWidget(_app(_profile(species: null)));
    await tester.pumpAndSettle();

    expect(find.text('BRUNO'), findsOneWidget);
    expect(find.text('Unknown'), findsOneWidget);
    // Falls back to the common card stock rather than rendering no stock.
    expect(find.text('COMMON'), findsOneWidget);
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
          animalRepositoryProvider.overrideWithValue(
            ThrowingAnimalRepository(),
          ),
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

    // Scoped to the timeline: the card face also credits the first
    // discoverer, so an unscoped match would find two Krishnas and the
    // ordering check below would compare the wrong pair of widgets.
    Finder inTimeline(String name) => find.descendant(
      of: find.byType(JourneyTimeline),
      matching: find.textContaining(name),
    );

    expect(find.text("BRUNO'S JOURNEY"), findsOneWidget);
    expect(inTimeline('Krishna'), findsOneWidget);
    expect(inTimeline('Arun'), findsOneWidget);

    // Order, not merely presence: the timeline is a history.
    final krishna = tester.getTopLeft(inTimeline('Krishna')).dy;
    final arun = tester.getTopLeft(inTimeline('Arun')).dy;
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
    await _scrollTo(tester, find.byType(ObservationBars));

    for (final n in ['8', '7', '6', '5']) {
      expect(
        find.descendant(
          of: find.byType(ObservationBars),
          matching: find.text(n),
        ),
        findsOneWidget,
        reason: 'bar for $n',
      );
    }
  });

  testWidgets('the disclaimer appears wherever health is shown', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text(HealthObservation.disclaimer));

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

  // Both of the following were found by looking at the screen, not by running
  // the suite. They are written down here so the next person does not have to
  // find them the same way.

  testWidgets('the card clears the status bar', (tester) async {
    // The card used to start at y=0 and the system clock sat on its face. A
    // ListView draws from the top of its viewport, so the inset has to be
    // spent as padding; nothing about the widget tree hints that it is
    // missing, which is why this went out looking finished.
    //
    // Differential, not absolute. An absolute "card top is at least 48"
    // passes without any inset handling at all, because the control row above
    // the card is itself 48dp tall -- mutation testing caught that version
    // sitting green while the bug was reinstated. What has to be true is that
    // the inset MOVES the card, so both cases are measured.
    const inset = 48.0;

    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();
    final flush = tester.getTopLeft(find.byType(SpecimenCard)).dy;

    await tester.pumpWidget(_app(_profile(), topInset: inset));
    await tester.pumpAndSettle();
    final inserted = tester.getTopLeft(find.byType(SpecimenCard)).dy;

    expect(inserted - flush, inset);
  });

  testWidgets('the back and share controls sit off the card face', (
    tester,
  ) async {
    // They are painted in AppColors.text, whose contrast against the app
    // ground is asserted in theme_test. That guarantee only holds while they
    // are ON the ground: laid over a card they inherit whatever stock the
    // rarity picked, and a light icon on a pale lavender wash disappears
    // completely. So the assertion is geometric, not chromatic.
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    final cardTop = tester.getTopLeft(find.byType(SpecimenCard)).dy;

    for (final icon in [Icons.arrow_back, Icons.ios_share]) {
      final control = find.ancestor(
        of: find.byIcon(icon),
        matching: find.byType(IconButton),
      );
      expect(control, findsOneWidget, reason: '$icon is on the card screen');
      expect(
        tester.getBottomLeft(control).dy,
        lessThanOrEqualTo(cardTop),
        reason: '$icon must not overlap the card',
      );
    }
  });
}
