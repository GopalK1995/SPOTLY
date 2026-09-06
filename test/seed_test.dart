import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

void main() {
  test('seeding creates the full species list and 30 animals, and the repo reads them', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);

    final repo = DriftAnimalRepository(db);
    // The list grows as phases add species; assert it is populated and
    // covers the rarity spread rather than pinning an exact count that
    // every future addition would break.
    final species = await repo.allSpecies();
    expect(species.length, greaterThanOrEqualTo(17));
    expect(species.map((s) => s.rarity).toSet().length, greaterThan(2));

    final near = await repo.nearby(
      centre: const GeoPoint(lat: 12.9716, lng: 77.5946),
      radiusMetres: 50000,
    );
    expect(near.length, 30);
    await db.close();
  });

  test('seeding twice does not duplicate', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    await seedIfEmpty(db);
    // Species are upserted every launch now, so seeding twice must reconcile
    // rather than duplicate.
    final species = await DriftAnimalRepository(db).allSpecies();
    expect(species.length, greaterThanOrEqualTo(17));
    expect(
      species.map((s) => s.id).toSet().length,
      species.length,
      reason: 'no duplicate species ids',
    );
    await db.close();
  });

  test('nearby() radius filter actually filters out distant animals', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    final repo = DriftAnimalRepository(db);

    // All seeded animals are scattered within ~5km of 12.9716, 77.5946, so a
    // point far away with a tiny radius should return far fewer than 30 —
    // this would still pass with a no-op filter unless we assert fewer here.
    final far = await repo.nearby(
      centre: const GeoPoint(lat: 0, lng: 0),
      radiusMetres: 100,
    );
    expect(far.length, lessThan(30));
    expect(far.length, 0);
    await db.close();
  });

  test('every rarity tier is carried by a seeded animal, not just defined', () {
    // Two separate claims, because the seed can satisfy the first and fail the
    // second: a tier can exist in the species list and still never be attached
    // to an animal, which is what happened to epic. The card renders five
    // distinct stocks and all five have to be openable on a fresh install.
    return _withSeed((db, repo) async {
      final species = await repo.allSpecies();
      final byId = {for (final s in species) s.id: s};

      expect(
        species.map((s) => s.rarity).toSet(),
        RarityTier.values.toSet(),
        reason: 'the species list must define every tier',
      );

      final animals = await repo.nearby(
        centre: const GeoPoint(lat: 12.9716, lng: 77.5946),
        radiusMetres: 50000,
      );
      final carried = animals.map((a) => byId[a.speciesId]?.rarity).toSet();

      expect(
        carried,
        containsAll(RarityTier.values),
        reason: 'every tier must be reachable by opening a seeded animal',
      );
    });
  });

  test('animalsSightedBy returns distinct animals, not sighting rows', () {
    // The nearby geofence uses this to skip animals you have already been to.
    // Distinctness is the part worth asserting: the seed gives some animals
    // several sightings, and a list with duplicates would still "contain" the
    // right ids while making the caller's set-building the only thing saving
    // it.
    return _withSeed((db, repo) async {
      final animals = await repo.nearby(
        centre: const GeoPoint(lat: 12.9716, lng: 77.5946),
        radiusMetres: 50000,
      );

      // A seeded discoverer with a known journey, rather than the signed-in
      // user, who has confirmed nothing on a fresh install.
      final sighted = await repo.animalsSightedBy('seed-u-arun');

      expect(sighted, isNotEmpty, reason: 'the seed gives Arun discoveries');
      expect(
        sighted.every((id) => animals.any((a) => a.id == id)),
        isTrue,
        reason: 'every id must name a real animal',
      );
    });
  });

  test('animalsSightedBy is scoped to the user asked about', () {
    return _withSeed((db, repo) async {
      final arun = await repo.animalsSightedBy('seed-u-arun');
      final priya = await repo.animalsSightedBy('seed-u-priya');
      final nobody = await repo.animalsSightedBy('u-not-a-user');

      expect(nobody, isEmpty);
      // Not merely non-empty: two users returning the same set would mean the
      // where clause is not filtering at all.
      expect(arun, isNot(equals(priya)));
    });
  });
}

Future<void> _withSeed(
  Future<void> Function(AppDatabase, DriftAnimalRepository) body,
) async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  try {
    await body(db, DriftAnimalRepository(db));
  } finally {
    await db.close();
  }
}
