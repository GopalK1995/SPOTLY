import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/core/database/sync_outbox_writer.dart';
import 'package:spotly/core/sync/outbox_drainer.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/photo_path.dart';

const _me = 'a1b2c3d4-0000-4000-8000-000000000001';
const _here = GeoPoint(lat: 12.9716, lng: 77.5946);
const _devicePath = '/data/user/0/tech.spotly.spotly/files/photos/x.jpg';

Animal _animal(String id) => Animal(
  id: id,
  name: 'Bruno',
  speciesId: 's1',
  photoUrl: _devicePath,
  approxLocation: _here,
  sightingCount: 0,
  lastSeenAt: DateTime(2026, 9, 16),
);

Sighting _sighting(String id, String animalId, {String? photo = _devicePath}) =>
    Sighting(
      id: id,
      animalId: animalId,
      userId: _me,
      photoPath: photo,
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

Map<String, Object?> _payload(SyncOutboxData row) =>
    jsonDecode(row.payload) as Map<String, Object?>;

void main() {
  group('the path that goes over the wire', () {
    test('is the server path, never the device path', () async {
      // `/data/user/0/...` means nothing on anyone else's phone. Sending it
      // would give every other device a broken image with a plausible-looking
      // value sitting in the column.
      final db = await _db();
      await DriftAnimalRepository(db)
          .publish(animal: _animal('a-1'), sighting: _sighting('s-1', 'a-1'));

      final queued = await SyncOutboxWriter(db).pending();
      final animal = _payload(queued.firstWhere((r) => r.entity == 'animal'));
      final sighting = _payload(
        queued.firstWhere((r) => r.entity == 'sighting'),
      );

      expect(animal['primary_photo'], 'animals/a-1/s-1.jpg');
      expect(sighting['photo'], 'animals/a-1/s-1.jpg');
      expect(animal['primary_photo'], isNot(contains('/data/')));
    });

    test('is null when there is no photo, not a broken pointer', () async {
      final db = await _db();
      await DriftAnimalRepository(db).publish(
        animal: _animal('a-1'),
        sighting: _sighting('s-1', 'a-1', photo: null),
      );

      final queued = await SyncOutboxWriter(db).pending();
      expect(
        _payload(
          queued.firstWhere((r) => r.entity == 'animal'),
        )['primary_photo'],
        isNull,
      );
      expect(
        queued.where((r) => r.entity == 'photo'),
        isEmpty,
        reason: 'nothing to upload',
      );
    });

    test('keys by sighting so a confirmation cannot overwrite the cover', () {
      // Keyed by animal, every later confirmation would replace the discovery
      // photo with someone else's snapshot.
      expect(
        PhotoPath.forSighting('a-1', 's-1'),
        isNot(PhotoPath.forSighting('a-1', 's-2')),
      );
    });

    test('tells a server path from a device path', () {
      expect(PhotoPath.isRemote('animals/a-1/s-1.jpg'), isTrue);
      expect(PhotoPath.isRemote(_devicePath), isFalse);
    });
  });

  test('the photo is queued after both rows', () async {
    // A discovery with a missing photo is still a discovery; a photo with no
    // discovery is an orphan nobody will ever collect. The queue is ordered,
    // so "after" is a guarantee rather than a hope.
    final db = await _db();
    await DriftAnimalRepository(db)
        .publish(animal: _animal('a-1'), sighting: _sighting('s-1', 'a-1'));

    final entities = (await SyncOutboxWriter(
      db,
    ).pending()).map((r) => r.entity).toList();

    expect(entities.last, 'photo');
    expect(entities.indexOf('photo'), greaterThan(entities.indexOf('animal')));
    expect(
      entities.indexOf('photo'),
      greaterThan(entities.indexOf('sighting')),
    );
  });

  test('confirming with a photo queues that photo too', () async {
    final db = await _db();
    final repo = DriftAnimalRepository(db);
    await repo.publish(
      animal: _animal('a-1'),
      sighting: _sighting('s-1', 'a-1'),
    );
    await repo.confirmSighting(_sighting('s-2', 'a-1'));

    final photos = (await SyncOutboxWriter(
      db,
    ).pending()).where((r) => r.entity == 'photo').toList();

    expect(photos.map((p) => p.entityId), ['s-1', 's-2']);
    expect(_payload(photos.last)['storage_path'], 'animals/a-1/s-2.jpg');
  });

  test('a seeded animal never queues a photo', () async {
    final db = await _db();
    await DriftAnimalRepository(db).confirmSighting(_sighting('s-9', 'a7'));

    expect(await SyncOutboxWriter(db).pending(), isEmpty);
  });

  group('draining photos', () {
    test('uploads the bytes and clears the row', () async {
      final db = await _db();
      await DriftAnimalRepository(db)
          .publish(animal: _animal('a-1'), sighting: _sighting('s-1', 'a-1'));

      final uploads = <({String local, String storage})>[];
      await OutboxDrainer(
        outbox: SyncOutboxWriter(db),
        push: (_, _, {required insertOnly}) async {},
        pushPhoto: ({required localPath, required storagePath}) async =>
            uploads.add((local: localPath, storage: storagePath)),
      ).drain();

      expect(uploads.single.local, _devicePath);
      expect(uploads.single.storage, 'animals/a-1/s-1.jpg');
      expect(await SyncOutboxWriter(db).pending(), isEmpty);
    });

    test('a drainer with no uploader fails rather than pretending', () async {
      // The honest default. A drainer with no way to upload has not uploaded
      // anything, and silently dropping the row would lose the photo for good.
      final db = await _db();
      await DriftAnimalRepository(db)
          .publish(animal: _animal('a-1'), sighting: _sighting('s-1', 'a-1'));

      final result = await OutboxDrainer(
        outbox: SyncOutboxWriter(db),
        push: (_, _, {required insertOnly}) async {},
      ).drain();

      expect(result.failed, 1);
      final left = await SyncOutboxWriter(db).pending();
      expect(left.single.entity, 'photo');
      expect(left.single.lastError, contains('no photo transport'));
    });

    test('a photo that fails does not block the rows behind it', () async {
      final db = await _db();
      final repo = DriftAnimalRepository(db);
      await repo.publish(
        animal: _animal('a-1'),
        sighting: _sighting('s-1', 'a-1'),
      );
      await repo.confirmSighting(_sighting('s-2', 'a-1', photo: null));

      final rows = <String>[];
      await OutboxDrainer(
        outbox: SyncOutboxWriter(db),
        push: (table, row, {required insertOnly}) async => rows.add(table),
        pushPhoto: ({required localPath, required storagePath}) async =>
            throw StateError('file is gone'),
      ).drain();

      // The second sighting is queued after the failed photo and must still
      // have been sent.
      expect(rows.where((t) => t == 'sightings').length, 2);
      expect((await SyncOutboxWriter(db).pending()).single.entity, 'photo');
    });
  });

  group('which path survives a pull', () {
    const remote = 'animals/a-1/s-1.jpg';

    test('the device path always wins', () async {
      // The worst bug of this phase. Pull overwrote the local absolute path
      // with the bucket key, and the user's own discoveries lost their photos
      // on their own phone -- after a sync that reported success.
      expect(
        PhotoPath.resolve(local: _devicePath, remote: remote),
        _devicePath,
      );
    });

    test('a remote path is taken when there is nothing local', () async {
      // An animal somebody else found. This device has no file for it.
      expect(PhotoPath.resolve(local: null, remote: remote), remote);
      expect(PhotoPath.resolve(local: '', remote: remote), remote);
    });

    test('a local row that already holds a remote path takes the update', () {
      // Once clobbered, a later pull should still be able to correct it.
      expect(
        PhotoPath.resolve(local: remote, remote: 'animals/a-1/s-2.jpg'),
        'animals/a-1/s-2.jpg',
      );
    });

    test('nothing anywhere is empty, not null', () {
      // primaryPhoto is non-nullable in the schema.
      expect(PhotoPath.resolve(local: null, remote: null), '');
    });
  });
}
