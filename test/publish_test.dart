import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/sighting.dart';

Future<AppDatabase> _db() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  return db;
}

final _animal = Animal(
  id: 'new-1',
  name: 'Bruno',
  speciesId: 's1',
  photoUrl: '/data/user/0/tech.spotly.spotly/files/photos/new-1.jpg',
  approxLocation: const GeoPoint(lat: 12.9716, lng: 77.5946),
  sightingCount: 1,
  lastSeenAt: DateTime(2026, 9, 5),
);

final _sighting = Sighting(
  id: 'sig-1',
  animalId: 'new-1',
  userId: 'u-test',
  photoPath: '/data/user/0/tech.spotly.spotly/files/photos/new-1.jpg',
  location: const GeoPoint(lat: 12.9716, lng: 77.5946),
  health: HealthObservation.healthy,
  observedAt: DateTime(2026, 9, 5),
);

void main() {
  test('publishing writes the animal', () async {
    final db = await _db();
    await DriftAnimalRepository(db)
        .publish(animal: _animal, sighting: _sighting);

    final row = await (db.select(
      db.animals,
    )..where((t) => t.id.equals('new-1'))).getSingleOrNull();
    expect(row, isNotNull);
    expect(row!.name, 'Bruno');
    expect(row.speciesId, 's1');

    await db.close();
  });

  test('publishing also writes the first sighting', () async {
    // An animal profile is built FROM its sightings. If capture writes only
    // the animal, Phase 4's timeline is empty for every animal ever created.
    final db = await _db();
    await DriftAnimalRepository(db)
        .publish(animal: _animal, sighting: _sighting);

    final rows = await (db.select(
      db.sightings,
    )..where((t) => t.animalId.equals('new-1'))).get();
    expect(rows, hasLength(1));
    expect(rows.single.userId, 'u-test');
    expect(rows.single.healthObservation, 'healthy');

    await db.close();
  });

  test('the new animal is returned by nearby()', () async {
    final db = await _db();
    final repo = DriftAnimalRepository(db);
    await repo.publish(animal: _animal, sighting: _sighting);

    final found = await repo.nearby(
      centre: const GeoPoint(lat: 12.9716, lng: 77.5946),
      radiusMetres: 1000,
    );
    expect(found.map((a) => a.id), contains('new-1'));

    await db.close();
  });

  test('publishing the same animal twice does not create two rows', () async {
    // Both rows go in one transaction, and a duplicate primary key must fail
    // the whole thing. Half a discovery is worse than none, because nothing
    // later notices it is half.
    final db = await _db();
    final repo = DriftAnimalRepository(db);
    await repo.publish(animal: _animal, sighting: _sighting);

    await expectLater(
      repo.publish(animal: _animal, sighting: _sighting),
      throwsA(anything),
    );

    final animals = await (db.select(
      db.animals,
    )..where((t) => t.id.equals('new-1'))).get();
    final sightings = await (db.select(
      db.sightings,
    )..where((t) => t.animalId.equals('new-1'))).get();
    expect(animals, hasLength(1));
    expect(sightings, hasLength(1), reason: 'the transaction must roll back');

    await db.close();
  });

  test(
    'species seeding is additive, so an existing install gains new species',
    () async {
      // seedIfEmpty used to return early when species existed, which would
      // mean nobody who installed before Phase 3 could ever pick a Bonnet
      // Macaque.
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await db
          .into(db.speciesTable)
          .insert(
            SpeciesTableCompanion.insert(
              id: 's1',
              name: 'Street Dog',
              category: 'Mammal',
              rarity: 'common',
              icon: 'dog',
            ),
          );

      await seedIfEmpty(db);

      final species = await db.select(db.speciesTable).get();
      expect(
        species.length,
        greaterThan(8),
        reason: 'the extended list must reach existing installs',
      );

      await db.close();
    },
  );
}
