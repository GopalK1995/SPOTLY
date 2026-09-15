import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';

Future<AppDatabase> _db() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  return db;
}

/// Adds a sighting directly, bypassing the repository, so these tests exercise
/// the read path in isolation from the write path.
Future<void> _addSighting(
  AppDatabase db, {
  required String id,
  required String animalId,
  required String userId,
  required DateTime at,
  HealthObservation health = HealthObservation.healthy,
  String? note,
}) async {
  await db
      .into(db.sightings)
      .insert(
        SightingsCompanion.insert(
          id: id,
          animalId: animalId,
          userId: userId,
          lat: 12.9,
          lng: 77.5,
          healthObservation: Value(health.name),
          notes: Value(note),
          observedAt: at,
          createdAt: at,
        ),
      );
}

/// A fresh animal these tests own outright.
///
/// Deliberately not a seeded animal: Task 2 gives every seeded animal a
/// backfilled journey, and a test that asserts on 'a1' would then be asserting
/// on the seed rather than on what it inserted.
Future<void> _addAnimal(AppDatabase db, String id) async {
  await db
      .into(db.animals)
      .insert(
        AnimalsCompanion.insert(
          id: id,
          name: 'Test',
          speciesId: 's1',
          primaryPhoto: 'assets/mock/test.jpg',
          createdBy: 'u1',
          approxLat: 12.9,
          approxLng: 77.5,
          lastSeenAt: DateTime(2026, 8, 29),
          createdAt: DateTime(2026, 8, 29),
        ),
      );
}

Future<void> _addUser(AppDatabase db, String id, String name) async {
  await db
      .into(db.users)
      .insert(
        UsersCompanion.insert(
          id: id,
          displayName: name,
          createdAt: DateTime(2026, 8, 1),
        ),
      );
}

void main() {
  test('an unknown animal has no profile', () async {
    final db = await _db();
    expect(await DriftAnimalRepository(db).profile('nope'), isNull);
    await db.close();
  });

  test('the journey is ordered oldest first', () async {
    final db = await _db();
    await _addAnimal(db, 'test-a');
    await _addUser(db, 'u-a', 'Arun');
    await _addSighting(
      db,
      id: 's3',
      animalId: 'test-a',
      userId: 'u-a',
      at: DateTime(2026, 8, 29),
    );
    await _addSighting(
      db,
      id: 's1',
      animalId: 'test-a',
      userId: 'u-a',
      at: DateTime(2026, 8, 23),
    );
    await _addSighting(
      db,
      id: 's2',
      animalId: 'test-a',
      userId: 'u-a',
      at: DateTime(2026, 8, 25),
    );

    final profile = await DriftAnimalRepository(db).profile('test-a');
    expect(
      profile!.journey.map((e) => e.sighting.id).toList(),
      containsAllInOrder(['s1', 's2', 's3']),
    );

    await db.close();
  });

  test('counts distinct discoverers, not sightings', () async {
    // Three sightings by two people is "3 sightings, 2 discoverers".
    final db = await _db();
    await _addAnimal(db, 'test-a');
    await _addUser(db, 'u-a', 'Arun');
    await _addUser(db, 'u-p', 'Priya');
    await _addSighting(
      db,
      id: 's1',
      animalId: 'test-a',
      userId: 'u-a',
      at: DateTime(2026, 8, 23),
    );
    await _addSighting(
      db,
      id: 's2',
      animalId: 'test-a',
      userId: 'u-p',
      at: DateTime(2026, 8, 25),
    );
    await _addSighting(
      db,
      id: 's3',
      animalId: 'test-a',
      userId: 'u-a',
      at: DateTime(2026, 8, 29),
    );

    final profile = await DriftAnimalRepository(db).profile('test-a');
    expect(profile!.sightingCount, 3);
    expect(profile.discovererCount, 2);

    await db.close();
  });

  test(
    'first spotted is the earliest sighting and names its observer',
    () async {
      final db = await _db();
      await _addAnimal(db, 'test-a');
      await _addUser(db, 'u-a', 'Arun');
      await _addUser(db, 'u-p', 'Priya');
      await _addSighting(
        db,
        id: 's2',
        animalId: 'test-a',
        userId: 'u-p',
        at: DateTime(2026, 8, 25),
      );
      await _addSighting(
        db,
        id: 's1',
        animalId: 'test-a',
        userId: 'u-a',
        at: DateTime(2026, 8, 23),
      );

      final profile = await DriftAnimalRepository(db).profile('test-a');
      expect(profile!.firstSpotted, DateTime(2026, 8, 23));
      expect(profile.firstDiscoverer, 'Arun');

      await db.close();
    },
  );

  test('observations are counted per state', () async {
    final db = await _db();
    await _addAnimal(db, 'test-a');
    await _addUser(db, 'u-a', 'Arun');
    var n = 0;
    for (final health in [
      HealthObservation.healthy,
      HealthObservation.healthy,
      HealthObservation.injured,
    ]) {
      await _addSighting(
        db,
        id: 's${n++}',
        animalId: 'test-a',
        userId: 'u-a',
        at: DateTime(2026, 8, 23),
        health: health,
      );
    }

    final profile = await DriftAnimalRepository(db).profile('test-a');
    expect(profile!.observations[HealthObservation.healthy], 2);
    expect(profile.observations[HealthObservation.injured], 1);
    expect(
      profile.observations[HealthObservation.needsAttention],
      0,
      reason: 'every state is present, so the card can render a full row',
    );

    await db.close();
  });

  test('a missing observer degrades to a placeholder, not a crash', () async {
    // sightings.userId has no foreign key, and Phase 1's handover history
    // means an id can outlive its user row. The card must still render.
    final db = await _db();
    await _addAnimal(db, 'test-a');
    await _addSighting(
      db,
      id: 's1',
      animalId: 'test-a',
      userId: 'ghost',
      at: DateTime(2026, 8, 23),
    );

    final profile = await DriftAnimalRepository(db).profile('test-a');
    expect(profile!.journey.first.observerName, isNotEmpty);
    expect(profile.firstDiscoverer, isNotEmpty);

    await db.close();
  });

  test('characteristics come from the note, split on commas', () async {
    final db = await _db();
    await _addAnimal(db, 'test-a');
    await _addUser(db, 'u-a', 'Arun');
    await _addSighting(
      db,
      id: 's1',
      animalId: 'test-a',
      userId: 'u-a',
      at: DateTime(2026, 8, 23),
      note: 'brown coat, bent left ear ,  blue collar ',
    );

    final profile = await DriftAnimalRepository(db).profile('test-a');
    expect(profile!.characteristics, [
      'brown coat',
      'bent left ear',
      'blue collar',
    ]);

    await db.close();
  });

  test(
    'the map count is the number of sighting rows, not the stored column',
    () async {
      // The bug this phase exists to kill: the seed wrote a count of 1-6 per
      // animal and never wrote a sighting, so the map claimed a history that
      // did not exist.
      //
      // Deliberately checked against raw rows rather than against `profile()`.
      // Comparing two derived numbers would pass no matter what either one did;
      // this fails the moment anything goes back to reading the column.
      final db = await _db();
      await _addAnimal(db, 'test-a');
      await _addSighting(
        db,
        id: 's1',
        animalId: 'test-a',
        userId: 'u1',
        at: DateTime(2026, 8, 23),
      );
      final repo = DriftAnimalRepository(db);

      final rows = <String, int>{};
      for (final s in await db.select(db.sightings).get()) {
        rows[s.animalId] = (rows[s.animalId] ?? 0) + 1;
      }

      final animals = await repo.nearby(
        centre: const GeoPoint(lat: 12.9716, lng: 77.5946),
        radiusMetres: 50000,
      );
      expect(
        animals,
        isNotEmpty,
        reason: 'the seed puts animals in this radius',
      );

      for (final animal in animals) {
        expect(
          animal.sightingCount,
          rows[animal.id] ?? 0,
          reason:
              '${animal.id} reports ${animal.sightingCount} sightings but the '
              'sightings table holds ${rows[animal.id] ?? 0}',
        );
      }

      await db.close();
    },
  );

  test('byId reports the same count as the map does', () async {
    // Two read paths, one number. They were allowed to disagree before,
    // because each read the column at a different moment.
    final db = await _db();
    await _addAnimal(db, 'test-a');
    await _addSighting(
      db,
      id: 's1',
      animalId: 'test-a',
      userId: 'u1',
      at: DateTime(2026, 8, 23),
    );
    await _addSighting(
      db,
      id: 's2',
      animalId: 'test-a',
      userId: 'u1',
      at: DateTime(2026, 8, 25),
    );

    expect((await DriftAnimalRepository(db).byId('test-a'))!.sightingCount, 2);
    await db.close();
  });
}
