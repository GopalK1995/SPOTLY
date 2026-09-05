import 'dart:math';

import 'package:drift/drift.dart';

import 'app_database.dart';

const _species = [
  ('s1', 'Street Dog', 'Mammal', 'common', 'dog'),
  ('s2', 'House Cat', 'Mammal', 'common', 'cat'),
  ('s3', 'House Crow', 'Bird', 'common', 'crow'),
  ('s4', 'Rock Pigeon', 'Bird', 'common', 'pigeon'),
  ('s5', 'Palm Squirrel', 'Mammal', 'uncommon', 'squirrel'),
  ('s6', 'Garden Lizard', 'Reptile', 'uncommon', 'lizard'),
  ('s7', 'Kingfisher', 'Bird', 'rare', 'kingfisher'),
  ('s8', 'Slender Loris', 'Mammal', 'legendary', 'loris'),
  // Added in Phase 3 so every PRD section 11 category is reachable through a
  // *specific* species. The categories themselves (Dog, Bird, ...) carry no
  // rarity, and rarity is the game mechanic.
  ('s9', 'Indian Cow', 'Mammal', 'common', 'cow'),
  ('s10', 'Goat', 'Mammal', 'common', 'goat'),
  ('s11', 'Horse', 'Mammal', 'rare', 'horse'),
  ('s12', 'Bonnet Macaque', 'Mammal', 'uncommon', 'monkey'),
  ('s13', 'Grey Langur', 'Mammal', 'rare', 'langur'),
  ('s14', 'Common Myna', 'Bird', 'common', 'myna'),
  ('s15', 'Rose-ringed Parakeet', 'Bird', 'uncommon', 'parakeet'),
  ('s16', 'Blue Tiger Butterfly', 'Insect', 'uncommon', 'butterfly'),
  ('s17', 'Other', 'Other', 'common', 'paw'),
];

const _names = [
  'Bruno',
  'Mishti',
  'Kalu',
  'Rani',
  'Simba',
  'Coco',
  'Bagheera',
  'Laddu',
  'Moti',
  'Chintu',
  'Pixel',
  'Ash',
  'Nimbu',
  'Toto',
  'Bubbles',
  'Rocky',
  'Zara',
  'Milo',
  'Pepper',
  'Juno',
  'Tara',
  'Oreo',
  'Kiwi',
  'Suzi',
  'Bolt',
  'Maya',
  'Chotu',
  'Nova',
  'Rio',
  'Dusty',
];

Future<void> seedIfEmpty(AppDatabase db) async {
  // Species are reconciled on every launch, NOT guarded by the emptiness
  // check below. Guarding them would mean anyone who installed before a new
  // species was added could never pick it: the early return would skip the
  // list forever.
  await db.batch((b) {
    for (final (id, name, cat, rarity, icon) in _species) {
      b.insert(
        db.speciesTable,
        SpeciesTableCompanion.insert(
          id: id,
          name: name,
          category: cat,
          rarity: rarity,
          icon: icon,
        ),
        onConflict: DoUpdate(
          (_) => SpeciesTableCompanion(
            name: Value(name),
            category: Value(cat),
            rarity: Value(rarity),
            icon: Value(icon),
          ),
        ),
      );
    }
  });

  // The animal seed stays guarded — re-seeding 30 demo animals on every
  // launch would bury the user's own discoveries.
  final existingAnimals = await db.select(db.animals).get();
  if (existingAnimals.isNotEmpty) return;

  final rnd = Random(20260823);
  final now = DateTime(2026, 8, 23);
  await db.batch((b) {
    for (var i = 0; i < 30; i++) {
      final sp = _species[rnd.nextInt(_species.length)];
      b.insert(
        db.animals,
        AnimalsCompanion.insert(
          id: 'a${i + 1}',
          name: _names[i],
          speciesId: sp.$1,
          primaryPhoto: 'assets/mock/${sp.$5}.jpg',
          createdBy: 'u1',
          approxLat: 12.9716 + (rnd.nextDouble() - 0.5) * 0.09,
          approxLng: 77.5946 + (rnd.nextDouble() - 0.5) * 0.09,
          lastSeenAt: now.subtract(Duration(hours: rnd.nextInt(240))),
          createdAt: now,
          sightingCount: Value(1 + rnd.nextInt(6)),
        ),
      );
    }
  });
}
