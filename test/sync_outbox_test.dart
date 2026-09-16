import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/core/database/sync_outbox_writer.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/sighting.dart';

const _me = 'a1b2c3d4-0000-4000-8000-000000000001';
const _here = GeoPoint(lat: 12.9716, lng: 77.5946);

Animal _animal(String id) => Animal(
  id: id,
  name: 'Bruno',
  speciesId: 's1',
  photoUrl: '/data/photos/bruno.jpg',
  approxLocation: _here,
  sightingCount: 0,
  lastSeenAt: DateTime(2026, 9, 16),
  discoveryPlace: 'Jayanagar',
);

Sighting _sighting(String id, String animalId, {String userId = _me}) =>
    Sighting(
      id: id,
      animalId: animalId,
      userId: userId,
      photoPath: '/data/photos/bruno.jpg',
      location: _here,
      health: HealthObservation.healthy,
      note: null,
      observedAt: DateTime(2026, 9, 16),
    );

Future<AppDatabase> _db() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  await db
      .into(db.users)
      .insert(
        UsersCompanion.insert(
          id: _me,
          displayName: 'Krishna',
          createdAt: DateTime(2026, 9, 1),
        ),
      );
  addTearDown(db.close);
  return db;
}

Future<List<SyncOutboxData>> _queue(AppDatabase db) =>
    SyncOutboxWriter(db).pending();

void main() {
  test('publishing queues the animal and its first sighting', () async {
    final db = await _db();
    await DriftAnimalRepository(db).publish(
      animal: _animal('a-real-1'),
      sighting: _sighting('s-real-1', 'a-real-1'),
    );

    final queued = await _queue(db);
    // Three: the animal, its sighting, and the photo's bytes. The fixture
    // carries a photo, and a photo is its own queue entry so that it can be
    // uploaded after the rows it belongs to.
    expect(
      queued.map((r) => r.entity),
      containsAll(['animal', 'sighting', 'photo']),
    );
    expect(queued, hasLength(3));
  });

  test('the queued animal carries only the fuzzed position', () async {
    // §22. The exact position is never stored on the device, so this asserts
    // that the value which leaves matches the value which was stored -- if a
    // future change started passing the raw fix through, these would differ.
    final db = await _db();
    await DriftAnimalRepository(db).publish(
      animal: _animal('a-real-1'),
      sighting: _sighting('s-real-1', 'a-real-1'),
    );

    final animal = (await _queue(db)).firstWhere((r) => r.entity == 'animal');
    final payload = jsonDecode(animal.payload) as Map<String, Object?>;

    expect(payload['approx_lat'], _here.lat);
    expect(payload['approx_lng'], _here.lng);
    expect(payload['created_by'], _me);
  });

  test('timestamps are queued as UTC', () async {
    // Postgres reads a bare local-time string as the SERVER's zone. From
    // Bangalore that moves every sighting 5.5 hours, and only for some users.
    final db = await _db();
    await DriftAnimalRepository(db).publish(
      animal: _animal('a-real-1'),
      sighting: _sighting('s-real-1', 'a-real-1'),
    );

    final row = (await _queue(db)).firstWhere((r) => r.entity == 'sighting');
    final observed = (jsonDecode(row.payload) as Map)['observed_at'] as String;

    expect(observed, endsWith('Z'));
    expect(DateTime.parse(observed).isUtc, isTrue);
  });

  test('confirming someone else\'s animal queues only the sighting', () async {
    // Confirming does not make the animal yours, and the server's update
    // policy would reject it. Queuing it fills the outbox with rows that can
    // only ever fail.
    final db = await _db();
    await DriftAnimalRepository(db).publish(
      animal: _animal('a-real-1'),
      sighting: _sighting('s-real-1', 'a-real-1'),
    );
    for (final row in await _queue(db)) {
      await SyncOutboxWriter(db).markSent(row.id);
    }
    expect(await _queue(db), isEmpty, reason: 'precondition');

    await DriftAnimalRepository(db)
        .confirmSighting(_sighting('s-real-2', 'a-real-1'));

    final queued = await _queue(db);
    // The sighting and its photo. NOT the animal: confirming does not make
    // someone else's discovery yours, and the server would reject it.
    expect(queued.map((r) => r.entity), ['sighting', 'photo']);
  });

  group('nothing seeded ever reaches the queue', () {
    test('a seeded animal is refused', () async {
      // a1..a30 exist with the SAME id on every install. One upload collides
      // with thirty other devices.
      final db = await _db();
      await DriftAnimalRepository(db)
          .confirmSighting(_sighting('s-real-9', 'a12'));

      expect(await _queue(db), isEmpty);
    });

    test('a seeded user is refused', () async {
      final db = await _db();
      await DriftAnimalRepository(db).publish(
        animal: _animal('a-real-1'),
        sighting: _sighting('s-x', 'a-real-1', userId: 'seed-u-arun'),
      );

      expect(await _queue(db), isEmpty);
    });

    test('a real user confirming a seeded animal is refused', () async {
      // The ordinary path, not an edge case: every seeded animal on the map
      // is confirmable.
      final db = await _db();
      await DriftAnimalRepository(db)
          .confirmSighting(_sighting('s-real-9', 'a7'));

      expect(await _queue(db), isEmpty);
    });
  });

  test('a write that rolls back queues nothing', () async {
    // The reason the enqueue is inside the transaction rather than after it.
    //
    // Forced with a duplicate primary key rather than a dangling foreign key:
    // this schema declares no foreign keys, so an orphan sighting inserts
    // perfectly happily and the first version of this test proved nothing. A
    // repeated id is also the realistic failure -- it is what a retried
    // confirmation looks like.
    final db = await _db();
    final repo = DriftAnimalRepository(db);

    await repo.publish(
      animal: _animal('a-real-1'),
      sighting: _sighting('s-real-1', 'a-real-1'),
    );
    final before = (await _queue(db)).length;

    await expectLater(
      repo.confirmSighting(_sighting('s-real-1', 'a-real-1')),
      throwsA(anything),
    );

    expect(
      await _queue(db),
      hasLength(before),
      reason: 'the rolled-back write must not have queued anything',
    );
  });

  test('the queue drains oldest first', () async {
    final db = await _db();
    final outbox = SyncOutboxWriter(db);

    for (var i = 1; i <= 3; i++) {
      await outbox.user(
        id: 'u-$i',
        displayName: 'User $i',
        createdAt: DateTime(2026, 9, i),
      );
      // Distinct createdAt values: enqueued in the same millisecond the order
      // would be arbitrary, and this test would pass or fail by luck.
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }

    expect((await outbox.pending()).map((r) => r.entityId), [
      'u-1',
      'u-2',
      'u-3',
    ]);
  });

  test('a failed row stays in the queue and counts its attempts', () async {
    // The outbox records what has NOT happened. A row deleted on failure is a
    // discovery that silently never reaches the server.
    final db = await _db();
    final outbox = SyncOutboxWriter(db);
    await outbox.user(
      id: 'u-1',
      displayName: 'Krishna',
      createdAt: DateTime(2026, 9, 1),
    );

    final row = (await outbox.pending()).single;
    await outbox.markFailed(row.id, 'no network');

    final after = (await outbox.pending()).single;
    expect(after.id, row.id);
    expect(after.attempts, 1);
    expect(after.lastError, 'no network');

    await outbox.markFailed(row.id, 'no network');
    expect((await outbox.pending()).single.attempts, 2);
  });

  test('a sent row leaves the queue', () async {
    final db = await _db();
    final outbox = SyncOutboxWriter(db);
    await outbox.user(
      id: 'u-1',
      displayName: 'Krishna',
      createdAt: DateTime(2026, 9, 1),
    );

    await outbox.markSent((await outbox.pending()).single.id);
    expect(await outbox.pending(), isEmpty);
  });

  group('one entry per row', () {
    test('queuing the same row twice replaces rather than appends', () async {
      // Found on a device: a re-run backfill queued a second copy of every
      // sighting already waiting, leaving four rows describing two facts.
      final db = await _db();
      final outbox = SyncOutboxWriter(db);

      await outbox.user(
        id: 'u-1',
        displayName: 'Krishna',
        createdAt: DateTime(2026, 9, 1),
      );
      await outbox.user(
        id: 'u-1',
        displayName: 'Krishna R',
        createdAt: DateTime(2026, 9, 1),
      );

      final queued = await outbox.pending();
      expect(queued, hasLength(1));
      // The NEWER payload wins: it describes the row as it is now.
      expect(queued.single.payload, contains('Krishna R'));
    });

    test('different rows of the same kind both stay', () async {
      final db = await _db();
      final outbox = SyncOutboxWriter(db);

      await outbox.user(
        id: 'u-1',
        displayName: 'A',
        createdAt: DateTime(2026, 9, 1),
      );
      await outbox.user(
        id: 'u-2',
        displayName: 'B',
        createdAt: DateTime(2026, 9, 1),
      );

      expect(await outbox.pending(), hasLength(2));
    });

    test("re-queuing does not reset a failing row attempt count", () async {
      // Otherwise a permanently rejected row gets a fresh budget every time
      // the backfill runs, and retries forever.
      final db = await _db();
      final outbox = SyncOutboxWriter(db);

      await outbox.user(
        id: 'u-1',
        displayName: 'Krishna',
        createdAt: DateTime(2026, 9, 1),
      );
      await outbox.markFailed((await outbox.pending()).single.id, 'nope');

      await outbox.user(
        id: 'u-1',
        displayName: 'Krishna',
        createdAt: DateTime(2026, 9, 1),
      );

      expect((await outbox.pending()).single.attempts, 1);
    });
  });
}
