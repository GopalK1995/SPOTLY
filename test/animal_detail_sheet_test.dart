import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/explore/widgets/animal_detail_sheet.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/species.dart';

final _animal = Animal(
  id: 'a1',
  name: 'Bagheera',
  speciesId: 's8',
  photoUrl: 'assets/mock/loris.jpg',
  approxLocation: const GeoPoint(lat: 12.9716, lng: 77.5946),
  lastSeenAt: DateTime(2026, 8, 30),
  sightingCount: 4,
);

const _species = Species(
  id: 's8',
  name: 'Slender Loris',
  category: 'Mammal',
  rarity: RarityTier.legendary,
  icon: 'loris',
);

Widget _sheet({Species? species}) => MaterialApp(
  home: Scaffold(
    body: AnimalDetailSheet(animal: _animal, species: species),
  ),
);

void main() {
  testWidgets('leads with the animal, not the species', (tester) async {
    await tester.pumpWidget(_sheet(species: _species));
    await tester.pumpAndSettle();

    expect(find.text('Bagheera'), findsOneWidget);
    expect(find.text('Slender Loris'), findsOneWidget);
  });

  testWidgets(
    'shows the rarity tier — the game mechanic the old sheet omitted',
    (tester) async {
      await tester.pumpWidget(_sheet(species: _species));
      await tester.pumpAndSettle();

      expect(find.text('Legendary'), findsOneWidget);
    },
  );

  testWidgets('shows sighting count and last seen', (tester) async {
    await tester.pumpWidget(_sheet(species: _species));
    await tester.pumpAndSettle();

    expect(find.text('4'), findsOneWidget);
    expect(find.text('sightings'), findsOneWidget);
    expect(find.text('Last seen'), findsOneWidget);
  });

  testWidgets('a single sighting is not called "sightings"', (tester) async {
    final once = Animal(
      id: 'a2',
      name: 'Mishti',
      speciesId: 's1',
      photoUrl: 'assets/mock/cat.jpg',
      approxLocation: const GeoPoint(lat: 12.97, lng: 77.59),
      lastSeenAt: DateTime(2026, 8, 30),
      sightingCount: 1,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AnimalDetailSheet(animal: once, species: null)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('sighting'), findsOneWidget);
    expect(find.text('sightings'), findsNothing);
  });

  testWidgets('an unknown species does not blank the sheet', (tester) async {
    // speciesById can miss: the map renders before allSpecies resolves, and
    // a null species must not take the animal's name down with it.
    await tester.pumpWidget(_sheet(species: null));
    await tester.pumpAndSettle();

    expect(find.text('Bagheera'), findsOneWidget);
    expect(find.text('Species unknown'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
