import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../shared/photo_path.dart';
import '../../shared/sync_identity.dart';
import 'app_database.dart';

const _uuid = Uuid();

/// Appends to the outbox, and refuses to append the things that must not sync.
///
/// Every method here is meant to be called **inside the same transaction** as
/// the write it describes. That is the whole design: a capture that succeeds
/// locally and then loses signal must still be queued, and a capture that
/// fails locally must not be. Enqueuing afterwards, outside the transaction,
/// is how those two facts come apart — and the window is small enough that it
/// would pass every test and fail on a real phone in a lift.
class SyncOutboxWriter {
  final AppDatabase _db;
  const SyncOutboxWriter(this._db);

  /// Timestamps go over the wire as UTC ISO-8601.
  ///
  /// Postgres stores `timestamptz`, and a local-time string with no offset is
  /// interpreted as the SERVER's zone. Bangalore is UTC+5:30, so a sighting
  /// recorded at 09:00 would land in the afternoon — and only for some users,
  /// which is the kind of bug that gets blamed on the user's clock.
  static String _time(DateTime t) => t.toUtc().toIso8601String();

  Future<void> _enqueue({
    required String entity,
    required String entityId,
    required Map<String, Object?> payload,
    String op = 'upsert',
  }) async {
    // One entry per (entity, id), replaced rather than appended.
    //
    // Found on a device: a re-run backfill queued a second copy of every
    // sighting already waiting, so the queue held four rows describing two
    // facts. Two copies of one row are not two pieces of work -- the second
    // push is a no-op at best -- and they make the "changes waiting" count on
    // Profile a number the user cannot reconcile with anything.
    //
    // The NEWER payload wins, because it describes the row as it is now.
    final existing =
        await (_db.select(_db.syncOutbox)..where(
              (t) => t.entity.equals(entity) & t.entityId.equals(entityId),
            ))
            .getSingleOrNull();

    if (existing != null) {
      await (_db.update(
        _db.syncOutbox,
      )..where((t) => t.id.equals(existing.id))).write(
        SyncOutboxCompanion(
          payload: Value(jsonEncode(payload)),
          op: Value(op),
          // Attempts and the queue position are kept: a row that has been
          // failing is still that same failing row, and resetting its
          // budget would let a permanently rejected row retry forever.
        ),
      );
      return;
    }

    await _db
        .into(_db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: _uuid.v4(),
            entity: entity,
            entityId: entityId,
            op: op,
            payload: jsonEncode(payload),
            createdAt: DateTime.now(),
          ),
        );
  }

  /// Queues an animal, unless it is seeded.
  ///
  /// Refused at ENQUEUE rather than at drain. A check at drain time is a check
  /// that runs on a device which may never come back online, and meanwhile the
  /// queue quietly fills with rows that can only ever be discarded.
  Future<void> animal({
    required String id,
    required String name,
    required String speciesId,
    required String createdBy,
    required double approxLat,
    required double approxLng,
    required String primaryPhoto,
    String? discoveryPlace,
    required DateTime lastSeenAt,
    required DateTime createdAt,

    /// The sighting whose photo becomes this animal's cover. Null when the
    /// caller has no photo to offer, which leaves `primary_photo` empty rather
    /// than pointing at a device path no other phone can open.
    String? photoSightingId,
  }) async {
    if (SyncIdentity.mustNotSync(userId: createdBy, animalId: id)) return;

    await _enqueue(
      entity: 'animal',
      entityId: id,
      payload: {
        'id': id,
        'name': name,
        'species_id': speciesId,
        'created_by': createdBy,
        // Already fuzzed ~150m at capture (§22): the exact position is never
        // stored on the device, so there is nothing finer here to leak.
        'approx_lat': approxLat,
        'approx_lng': approxLng,
        // The SERVER path, never the device path. `/data/user/0/...` means
        // nothing to anyone else, and storing it would give every other phone
        // a broken image with a plausible-looking value in the column.
        'primary_photo': photoSightingId == null
            ? null
            : PhotoPath.forSighting(id, photoSightingId),
        'discovery_place': discoveryPlace,
        'last_seen_at': _time(lastSeenAt),
        'created_at': _time(createdAt),
        'updated_at': _time(DateTime.now()),
      },
    );
  }

  Future<void> sighting({
    required String id,
    required String animalId,
    required String userId,
    required double lat,
    required double lng,
    String? photo,
    String? healthObservation,
    String? notes,
    required DateTime observedAt,
    required DateTime createdAt,
  }) async {
    if (SyncIdentity.mustNotSync(userId: userId, animalId: animalId)) return;

    await _enqueue(
      entity: 'sighting',
      entityId: id,
      payload: {
        'id': id,
        'animal_id': animalId,
        'user_id': userId,
        'lat': lat,
        'lng': lng,
        'photo': photo == null ? null : PhotoPath.forSighting(animalId, id),
        'health_observation': healthObservation,
        'notes': notes,
        'observed_at': _time(observedAt),
        'created_at': _time(createdAt),
      },
    );
  }

  /// Queues a photo's bytes for upload.
  ///
  /// Separate from the row, and enqueued after it, because a discovery with a
  /// missing photo is still a discovery while a photo with no discovery is an
  /// orphan nobody will ever collect. The queue is ordered, so "after" is
  /// guaranteed rather than hoped for.
  Future<void> photo({
    required String animalId,
    required String sightingId,
    required String userId,
    required String localPath,
  }) async {
    if (SyncIdentity.mustNotSync(userId: userId, animalId: animalId)) return;

    await _enqueue(
      entity: 'photo',
      entityId: sightingId,
      payload: {
        'local_path': localPath,
        'storage_path': PhotoPath.forSighting(animalId, sightingId),
      },
    );
  }

  Future<void> user({
    required String id,
    required String displayName,
    String? profilePhoto,
    required DateTime createdAt,
  }) async {
    if (SyncIdentity.isSeedUser(id)) return;

    await _enqueue(
      entity: 'user',
      entityId: id,
      payload: {
        'id': id,
        'display_name': displayName,
        'profile_photo': profilePhoto,
        'created_at': _time(createdAt),
        'updated_at': _time(DateTime.now()),
      },
    );
  }

  /// Queues a friendship.
  ///
  /// Refused when EITHER side is seeded. Phase 6's friends are invented
  /// people; pushing a friendship to one would create a row pointing at a user
  /// that does not exist on the server, and the foreign-key-free schema would
  /// accept it silently.
  Future<void> friendship({
    required String id,
    required String userId,
    required String friendUserId,
    required String status,
    required DateTime createdAt,
  }) async {
    if (SyncIdentity.isSeedUser(userId) ||
        SyncIdentity.isSeedUser(friendUserId)) {
      return;
    }

    await _enqueue(
      entity: 'friendship',
      entityId: id,
      payload: {
        'id': id,
        'user_id': userId,
        'friend_user_id': friendUserId,
        'status': status,
        'created_at': _time(createdAt),
      },
    );
  }

  Future<void> userBadge({
    required String id,
    required String userId,
    required String badgeId,
    required DateTime earnedAt,
  }) async {
    if (SyncIdentity.isSeedUser(userId)) return;

    await _enqueue(
      entity: 'user_badge',
      entityId: id,
      payload: {
        'id': id,
        'user_id': userId,
        'badge_id': badgeId,
        'earned_at': _time(earnedAt),
      },
    );
  }

  /// Everything waiting, oldest first.
  Future<List<SyncOutboxData>> pending({int limit = 50}) =>
      (_db.select(_db.syncOutbox)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
            ..limit(limit))
          .get();

  Future<void> markSent(String id) =>
      (_db.delete(_db.syncOutbox)..where((t) => t.id.equals(id))).go();

  /// Leaves the row in place and records why.
  ///
  /// Not deleted and not moved to a dead-letter table: the outbox is a record
  /// of what has NOT happened yet, and a row that disappears on failure is a
  /// discovery that silently never reaches the server.
  Future<void> markFailed(String id, String error) => _db.customStatement(
    'UPDATE sync_outbox SET attempts = attempts + 1, last_error = ? '
    'WHERE id = ?',
    [error, id],
  );
}
