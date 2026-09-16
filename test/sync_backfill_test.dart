import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/core/database/sync_outbox_writer.dart';
import 'package:spotly/core/sync/sync_backfill.dart';

const _me = 'a1b2c3d4-0000-4000-8000-000000000001';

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

/// Writes an animal and a sighting the way Phase 3 did, WITHOUT touching the
/// outbox — which is exactly the state a device upgrading into Phase 8 is in.
Future<void> _preOutboxDiscovery(
  AppDatabase db, {
  required String animalId,
  required String sightingId,
  String owner = _me,
}) async {
  await db
      .into(db.animals)
      .insert(
        AnimalsCompanion.insert(
          id: animalId,
          name: 'Shadow',
          speciesId: 's1',
          primaryPhoto: '/data/photos/shadow.jpg',
          createdBy: owner,
          approxLat: 12.97,
          approxLng: 77.59,
          lastSeenAt: DateTime(2026, 9, 10),
          createdAt: DateTime(2026, 9, 10),
          discoveryPlace: const Value('Jayanagar'),
        ),
      );
  await db
      .into(db.sightings)
      .insert(
        SightingsCompanion.insert(
          id: sightingId,
          animalId: animalId,
          userId: owner,
          // A photo, so the backfill's photo path is actually exercised. A
          // photoless fixture would let the whole feature regress unnoticed.
          photo: const Value('/data/photos/shadow.jpg'),
          lat: 12.97,
          lng: 77.59,
          observedAt: DateTime(2026, 9, 10),
          createdAt: DateTime(2026, 9, 10),
        ),
      );
}

void main() {
  test('discoveries made before the outbox existed get queued', () async {
    // The bug this exists for. On a real device the server held zero rows
    // while Profile said "Backed up -- everything on this phone is saved",
    // because the queue was empty and nothing had ever put these in it.
    final db = await _db();
    await _preOutboxDiscovery(db, animalId: 'a-old-1', sightingId: 's-old-1');

    expect(
      await SyncOutboxWriter(db).pending(),
      isEmpty,
      reason: 'precondition',
    );

    final queued = await SyncBackfill(db).run(_me);

    // Three: the animal, its sighting, and my own profile row.
    // Four: my profile row, the animal, its sighting, and the photo.
    expect(queued, 4);
    final entities = (await SyncOutboxWriter(
      db,
    ).pending()).map((r) => r.entity);
    expect(entities, containsAll(['animal', 'sighting', 'user', 'photo']));
  });

  test('running twice queues nothing the second time', () async {
    // Without the marker every launch would re-queue the whole collection.
    // The upsert makes that harmless on the server and a pile of pointless
    // uploads on a phone.
    final db = await _db();
    await _preOutboxDiscovery(db, animalId: 'a-old-1', sightingId: 's-old-1');

    expect(await SyncBackfill(db).run(_me), 4);
    expect(await SyncBackfill(db).run(_me), 0);
    expect(await SyncOutboxWriter(db).pending(), hasLength(4));
  });

  test('someone else\'s animal is not queued as mine', () async {
    final db = await _db();
    await _preOutboxDiscovery(
      db,
      animalId: 'a-theirs',
      sightingId: 's-theirs',
      owner: 'someone-else',
    );

    // One: my own profile row. Their animal stays theirs.
    expect(await SyncBackfill(db).run(_me), 1);
    expect((await SyncOutboxWriter(db).pending()).single.entity, 'user');
  });

  test('my sighting on someone else\'s animal IS queued', () async {
    // Confirming another person's discovery is my sighting on their animal,
    // and it is just as much mine to back up. Taking sightings by animal
    // rather than by user would lose every confirmation I have ever made.
    final db = await _db();
    await _preOutboxDiscovery(
      db,
      animalId: 'a-theirs',
      sightingId: 's-theirs',
      owner: 'someone-else',
    );
    await db
        .into(db.sightings)
        .insert(
          SightingsCompanion.insert(
            id: 's-mine',
            animalId: 'a-theirs',
            userId: _me,
            lat: 12.97,
            lng: 77.59,
            observedAt: DateTime(2026, 9, 11),
            createdAt: DateTime(2026, 9, 11),
          ),
        );

    expect(
      await SyncBackfill(db).run(_me),
      2,
      reason: 'my row and my sighting',
    );
    final queued = await SyncOutboxWriter(db).pending();
    final sighting = queued.firstWhere((r) => r.entity == 'sighting');
    expect(sighting.entityId, 's-mine');
  });

  test('the seeded collection is never queued', () async {
    // seedIfEmpty writes 30 animals owned by invented people, and a1..a30
    // exist with the same ids on every install.
    final db = await _db();

    // Only my own profile row. None of the 30 seeded animals.
    expect(await SyncBackfill(db).run(_me), 1);
    expect((await SyncOutboxWriter(db).pending()).single.entity, 'user');
  });

  test('a seeded user backfills nothing', () async {
    final db = await _db();
    expect(await SyncBackfill(db).run('seed-u-arun'), 0);
    expect(await SyncOutboxWriter(db).pending(), isEmpty);
  });

  test('a confirmation on a SEEDED animal is not queued', () async {
    // The ordinary case: every animal on the map at install time is seeded,
    // so most early confirmations point at one.
    final db = await _db();
    await db
        .into(db.sightings)
        .insert(
          SightingsCompanion.insert(
            id: 's-on-seed',
            animalId: 'a7',
            userId: _me,
            lat: 12.97,
            lng: 77.59,
            observedAt: DateTime(2026, 9, 11),
            createdAt: DateTime(2026, 9, 11),
          ),
        );

    expect(await SyncBackfill(db).run(_me), 1, reason: 'my profile row only');
    expect((await SyncOutboxWriter(db).pending()).single.entity, 'user');
  });

  test('a backfill whose behaviour changed can still reach old devices', () {
    // The marker is versioned for this reason. A device that ran v1 has a
    // 'done' row; if the key never changed, v2's extra work -- the user's own
    // profile row -- could never run there, and the only symptom would be
    // discoveries on the server belonging to nobody.
    return _db().then((db) async {
      // Stand in for a device that completed the PREVIOUS version.
      await db
          .into(db.syncState)
          .insert(
            SyncStateCompanion.insert(
              entity: 'outbox_backfill',
              lastSyncedAt: Value(DateTime(2026, 9, 15)),
            ),
          );

      expect(
        await SyncBackfill(db).run(_me),
        greaterThan(0),
        reason: 'v1 being done must not block v2',
      );
    });
  });

  test('an upgraded device uploads the photos it already has', () async {
    // Without this, every discovery made before Phase 8 arrives on the server
    // with a primary_photo naming an object that was never uploaded -- a
    // broken image with a perfectly plausible value in the column.
    final db = await _db();
    await _preOutboxDiscovery(db, animalId: 'a-old-1', sightingId: 's-old-1');

    await SyncBackfill(db).run(_me);
    final queued = await SyncOutboxWriter(db).pending();

    final photo = queued.singleWhere((r) => r.entity == 'photo');
    expect(photo.entityId, 's-old-1');

    // And the animal's cover names that same sighting, so the row and the
    // object it points at agree.
    final animal = queued.singleWhere((r) => r.entity == 'animal');
    expect(animal.payload, contains('animals/a-old-1/s-old-1.jpg'));
  });

  test('the cover is the earliest sighting that HAS a photo', () async {
    // Taking simply the earliest would name a photoless sighting and leave
    // primary_photo pointing at an object nothing ever uploads.
    final db = await _db();
    await db
        .into(db.animals)
        .insert(
          AnimalsCompanion.insert(
            id: 'a-old-2',
            name: 'Dusty',
            speciesId: 's1',
            primaryPhoto: '/data/photos/dusty.jpg',
            createdBy: _me,
            approxLat: 12.97,
            approxLng: 77.59,
            lastSeenAt: DateTime(2026, 9, 10),
            createdAt: DateTime(2026, 9, 10),
          ),
        );
    // Earliest, and photoless.
    await db
        .into(db.sightings)
        .insert(
          SightingsCompanion.insert(
            id: 's-early-nophoto',
            animalId: 'a-old-2',
            userId: _me,
            lat: 12.97,
            lng: 77.59,
            observedAt: DateTime(2026, 9, 1),
            createdAt: DateTime(2026, 9, 1),
          ),
        );
    await db
        .into(db.sightings)
        .insert(
          SightingsCompanion.insert(
            id: 's-later-photo',
            animalId: 'a-old-2',
            userId: _me,
            photo: const Value('/data/photos/dusty.jpg'),
            lat: 12.97,
            lng: 77.59,
            observedAt: DateTime(2026, 9, 5),
            createdAt: DateTime(2026, 9, 5),
          ),
        );

    await SyncBackfill(db).run(_me);
    final animal = (await SyncOutboxWriter(
      db,
    ).pending()).singleWhere((r) => r.entity == 'animal');

    expect(animal.payload, contains('animals/a-old-2/s-later-photo.jpg'));
  });

  test('a photo path clobbered by an earlier pull is repaired', () async {
    // Until the resolve() fix, merging a pulled row overwrote the local
    // absolute path with the server's bucket key, and the owner's own
    // discoveries stopped rendering on their own phone. Stopping it happening
    // again does not undo what already happened; this does.
    final db = await _db();
    await _preOutboxDiscovery(db, animalId: 'a-old-1', sightingId: 's-old-1');

    // Exactly what a pull used to leave behind: the animal holding a bucket
    // key, the sighting still holding the real file.
    await (db.update(db.animals)..where((a) => a.id.equals('a-old-1'))).write(
      const AnimalsCompanion(
        primaryPhoto: Value('animals/a-old-1/s-old-1.jpg'),
      ),
    );

    await SyncBackfill(db).run(_me);

    final repaired = await (db.select(
      db.animals,
    )..where((a) => a.id.equals('a-old-1'))).getSingle();

    expect(repaired.primaryPhoto, '/data/photos/shadow.jpg');
  });

  test('an animal with no local file is left alone', () async {
    // Somebody else's discovery. There is no device path to recover, and
    // inventing one would replace a working bucket key with a broken file
    // path -- the same bug pointing the other way.
    final db = await _db();
    await db
        .into(db.animals)
        .insert(
          AnimalsCompanion.insert(
            id: 'a-theirs',
            name: 'Pullo',
            speciesId: 's1',
            primaryPhoto: 'animals/a-theirs/s-x.jpg',
            createdBy: _me,
            approxLat: 12.97,
            approxLng: 77.59,
            lastSeenAt: DateTime(2026, 9, 10),
            createdAt: DateTime(2026, 9, 10),
          ),
        );

    await SyncBackfill(db).run(_me);

    final after = await (db.select(
      db.animals,
    )..where((a) => a.id.equals('a-theirs'))).getSingle();

    expect(after.primaryPhoto, 'animals/a-theirs/s-x.jpg');
  });
}
