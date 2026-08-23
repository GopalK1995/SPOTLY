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
];

const _names = ['Bruno', 'Mishti', 'Kalu', 'Rani', 'Simba', 'Coco', 'Bagheera', 'Laddu',
  'Moti', 'Chintu', 'Pixel', 'Ash', 'Nimbu', 'Toto', 'Bubbles', 'Rocky', 'Zara', 'Milo',
  'Pepper', 'Juno', 'Tara', 'Oreo', 'Kiwi', 'Suzi', 'Bolt', 'Maya', 'Chotu', 'Nova', 'Rio',
  'Dusty'];

Future<void> seedIfEmpty(AppDatabase db) async {
  final existing = await db.select(db.speciesTable).get();
  if (existing.isNotEmpty) return;

  await db.batch((b) {
    for (final (id, name, cat, rarity, icon) in _species) {
      b.insert(db.speciesTable, SpeciesTableCompanion.insert(
          id: id, name: name, category: cat, rarity: rarity, icon: icon));
    }
  });

  final rnd = Random(20260823);
  final now = DateTime(2026, 8, 23);
  await db.batch((b) {
    for (var i = 0; i < 30; i++) {
      final sp = _species[rnd.nextInt(_species.length)];
      b.insert(db.animals, AnimalsCompanion.insert(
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
      ));
    }
  });
}
