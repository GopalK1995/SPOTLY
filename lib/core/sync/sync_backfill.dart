import 'package:drift/drift.dart';

import '../../shared/photo_path.dart';
import '../../shared/sync_identity.dart';
import '../database/app_database.dart';
import '../database/sync_outbox_writer.dart';

/// Queues everything that was written before the outbox existed.
///
/// Phase 8 made every new write queue itself. Nothing made the OLD writes
/// queue themselves, so a device upgrading into this build had an empty outbox
/// and a collection that had never left the phone — and the app read that
/// empty queue and said "Backed up. Everything on this phone is saved."
///
/// That is the same lie `SyncPhase.unknown` was added to prevent, arriving by
/// a different route: an empty queue means "nothing is waiting", which is only
/// the same as "everything is saved" if everything was ever queued in the
/// first place.
///
/// Found on a device by checking the server and seeing zero rows under a
/// screen claiming otherwise.
class SyncBackfill {
  final AppDatabase _db;
  late final SyncOutboxWriter _outbox = SyncOutboxWriter(_db);

  SyncBackfill(this._db);

  /// The `sync_state` key that records this having been done.
  ///
  /// **Versioned, and the version is part of the key.** A once-per-install job
  /// whose behaviour later changes does not re-run: the marker from the old
  /// version is still there and still means "done".
  ///
  /// That bit me directly. Adding the user's own profile row to the backfill
  /// shipped a job that could never run again on any device that had already
  /// done v1 — the server kept no user row, and the only symptom was
  /// discoveries belonging to nobody. Bumping this is how a changed backfill
  /// reaches devices that already ran the old one.
  static const marker = 'outbox_backfill_v4';

  /// Queues [userId]'s own animals and sightings, once per install.
  ///
  /// Returns how many rows were queued. Zero on the second call, which is the
  /// property that matters: running twice would double every row in the queue,
  /// and while the upsert makes that harmless on the server it is a pile of
  /// pointless uploads on a phone.
  Future<int> run(String userId) async {
    if (SyncIdentity.isSeedUser(userId)) return 0;

    final done = await (_db.select(
      _db.syncState,
    )..where((s) => s.entity.equals(marker))).getSingleOrNull();
    if (done?.lastSyncedAt != null) return 0;

    var queued = 0;

    // One transaction, so a backfill interrupted halfway does not leave the
    // marker set over a partly-queued collection.
    await _db.transaction(() async {
      // The user's own row first.
      //
      // Nothing else ever enqueues it: Phase 1's handover writes it locally
      // and Phase 8 added no hook. Without this, every animal on the server
      // has a `created_by` pointing at a user that does not exist there, and
      // a friend opening your guide sees discoveries with no name on them.
      // Caught by querying the server after the first successful push and
      // finding two animals belonging to nobody.
      final me = await (_db.select(
        _db.users,
      )..where((u) => u.id.equals(userId))).getSingleOrNull();

      if (me != null) {
        await _outbox.user(
          id: me.id,
          displayName: me.displayName,
          profilePhoto: me.profilePhoto,
          createdAt: me.createdAt,
        );
        queued++;
      }

      final mine = await (_db.select(
        _db.animals,
      )..where((a) => a.createdBy.equals(userId))).get();

      // Repair anything an earlier pull clobbered.
      //
      // Until this build, merging a pulled row overwrote the local absolute
      // file path with the server's bucket key, and the owner's own
      // discoveries stopped rendering on their own phone. The fix stops it
      // happening again; it does not undo what already happened.
      //
      // The device path is recoverable because pull only ever touched
      // `animals`: the sighting that produced the photo still holds it.
      for (final a in mine) {
        if (!PhotoPath.isRemote(a.primaryPhoto)) continue;

        final onDisk =
            await (_db.select(_db.sightings)
                  ..where((s) => s.animalId.equals(a.id) & s.photo.isNotNull())
                  ..orderBy([(s) => OrderingTerm.asc(s.observedAt)])
                  ..limit(1))
                .getSingleOrNull();

        final recovered = onDisk?.photo;
        if (recovered != null && !PhotoPath.isRemote(recovered)) {
          await (_db.update(_db.animals)..where((x) => x.id.equals(a.id)))
              .write(AnimalsCompanion(primaryPhoto: Value(recovered)));
        }
      }

      for (final a in mine) {
        if (SyncIdentity.isSeedAnimal(a.id)) continue;

        // The cover is the earliest sighting that actually has a photo.
        // Taking simply the earliest would name a sighting with no photo and
        // leave primary_photo pointing at an object that never gets uploaded.
        final withPhoto =
            await (_db.select(_db.sightings)
                  ..where((s) => s.animalId.equals(a.id) & s.photo.isNotNull())
                  ..orderBy([(s) => OrderingTerm.asc(s.observedAt)])
                  ..limit(1))
                .getSingleOrNull();

        await _outbox.animal(
          id: a.id,
          name: a.name,
          speciesId: a.speciesId,
          createdBy: a.createdBy,
          approxLat: a.approxLat,
          approxLng: a.approxLng,
          primaryPhoto: a.primaryPhoto,
          discoveryPlace: a.discoveryPlace,
          lastSeenAt: a.lastSeenAt,
          createdAt: a.createdAt,
          photoSightingId: withPhoto?.id,
        );
        queued++;
      }

      // Sightings are taken by user, not by animal: confirming someone else's
      // discovery is your sighting on their animal, and it is just as much
      // yours to back up.
      final sightings = await (_db.select(
        _db.sightings,
      )..where((s) => s.userId.equals(userId))).get();

      for (final s in sightings) {
        if (SyncIdentity.isSeedAnimal(s.animalId)) continue;
        await _outbox.sighting(
          id: s.id,
          animalId: s.animalId,
          userId: s.userId,
          lat: s.lat,
          lng: s.lng,
          photo: s.photo,
          healthObservation: s.healthObservation,
          notes: s.notes,
          observedAt: s.observedAt,
          createdAt: s.createdAt,
        );
        queued++;

        // And its photo, after the row, exactly as a fresh capture does.
        // Without this an upgraded device uploads every discovery it has ever
        // made with a primary_photo pointing at a file that was never sent.
        final photo = s.photo;
        if (photo != null) {
          await _outbox.photo(
            animalId: s.animalId,
            sightingId: s.id,
            userId: s.userId,
            localPath: photo,
          );
          queued++;
        }
      }

      await _db
          .into(_db.syncState)
          .insertOnConflictUpdate(
            SyncStateCompanion.insert(
              entity: marker,
              lastSyncedAt: Value(DateTime.now()),
            ),
          );
    });

    return queued;
  }
}
