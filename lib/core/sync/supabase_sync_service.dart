import 'dart:io';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../shared/repositories/sync_service.dart';
import '../../shared/photo_path.dart';
import '../../shared/sync_identity.dart';
import '../database/app_database.dart';
import '../database/sync_outbox_writer.dart';
import 'outbox_drainer.dart';

/// Degrees of latitude per metre, near enough for a bounding box.
///
/// A box, not a radius: PostGIS would give a true circle, and turning it on
/// for one query is a migration, an extension and an index that has to be
/// maintained. The box is slightly generous at the corners, which costs a few
/// extra rows and no correctness — the app filters by real distance anyway
/// once the rows are local.
const _degreesPerMetre = 1 / 111320.0;

class SupabaseSyncService implements SyncService {
  final SupabaseClient _client;
  final AppDatabase _db;
  late final SyncOutboxWriter _outbox = SyncOutboxWriter(_db);

  SupabaseSyncService(this._client, this._db);

  @override
  Future<int> pendingCount() async =>
      (await _outbox.pending(limit: 1000)).length;

  @override
  Future<SyncOutcome> push() async {
    // Signed out, there is nothing to push AS. The queue keeps until there is.
    if (_client.auth.currentUser == null) {
      return SyncOutcome(pending: await pendingCount());
    }

    final result = await OutboxDrainer(
      outbox: _outbox,
      push: (table, row, {required insertOnly}) => insertOnly
          // ON CONFLICT DO NOTHING. Still an INSERT, so it needs only the
          // insert policy -- and it is idempotent, which is what a retry after
          // an ambiguous failure needs.
          ? _client
                .from(table)
                .upsert(row, onConflict: 'id', ignoreDuplicates: true)
          : _client.from(table).upsert(row, onConflict: 'id'),
      pushPhoto: _uploadPhoto,
    ).drain();

    return SyncOutcome(
      pushed: result.sent,
      pending: await pendingCount(),
      offline: result.offline,
    );
  }

  @override
  Future<SyncOutcome> pull({
    required double lat,
    required double lng,
    required double radiusMetres,
  }) async {
    if (_client.auth.currentUser == null) return const SyncOutcome();

    try {
      final dLat = radiusMetres * _degreesPerMetre;
      // Longitude degrees shrink with latitude. At Bangalore's 13° the error
      // is small, but the same code in Reykjavik would fetch half the box it
      // meant to, so the correction is here rather than assumed away.
      final dLng = dLat / _cosLatitude(lat);

      final rows =
          await _client
                  .from('animals')
                  .select()
                  .gte('approx_lat', lat - dLat)
                  .lte('approx_lat', lat + dLat)
                  .gte('approx_lng', lng - dLng)
                  .lte('approx_lng', lng + dLng)
                  .limit(300)
              as List<dynamic>;

      var merged = 0;
      for (final raw in rows) {
        final row = raw as Map<String, dynamic>;
        if (await _mergeAnimal(row)) merged++;
      }

      merged += await _pullFriendships();

      return SyncOutcome(pulled: merged, pending: await pendingCount());
    } on Object catch (e) {
      // Never throws: a failed pull leaves the map exactly as it was, which
      // is a complete and usable app.
      debugPrint('Pull failed: $e');
      return SyncOutcome(pending: await pendingCount(), offline: true);
    }
  }

  /// Brings back friendships involving me, in both directions.
  ///
  /// **Both directions matter.** RLS lets me read rows where I am either half,
  /// so somebody adding me is visible to my device — and without pulling the
  /// incoming ones, being added would be something only the other person could
  /// see, which is not a friendship so much as a note they wrote about me.
  ///
  /// The other person's profile is fetched too. The friends list renders names
  /// from local user rows, so a friendship pointing at someone this device has
  /// never heard of is dropped by `friendsOf` as a dangling row — it would
  /// simply not appear, with nothing anywhere saying why.
  Future<int> _pullFriendships() async {
    final me = _client.auth.currentUser?.id;
    if (me == null) return 0;

    final rows =
        await _client
                .from('friendships')
                .select()
                .or('user_id.eq.$me,friend_user_id.eq.$me')
                .limit(200)
            as List<dynamic>;

    var merged = 0;
    for (final raw in rows) {
      final row = raw as Map<String, dynamic>;
      final userId = row['user_id'] as String;
      final friendId = row['friend_user_id'] as String;

      // Whoever is not me.
      final other = userId == me ? friendId : userId;
      if (!await _ensureUser(other)) continue;

      await _db
          .into(_db.friends)
          .insertOnConflictUpdate(
            FriendsCompanion.insert(
              // Stored from MY side regardless of who wrote the row, so
              // `friendsOf(me)` finds it. The server keeps the original
              // direction; this device only ever asks "who are my friends".
              id: '$me:$other',
              userId: me,
              friendUserId: other,
              status: row['status'] as String? ?? 'accepted',
              createdAt:
                  DateTime.tryParse(row['created_at'] as String? ?? '')
                      ?.toLocal() ??
                  DateTime.now(),
            ),
          );
      merged++;
    }
    return merged;
  }

  /// Makes sure a user row exists locally. Returns whether it does now.
  Future<bool> _ensureUser(String id) async {
    final existing = await (_db.select(
      _db.users,
    )..where((u) => u.id.equals(id))).getSingleOrNull();
    if (existing != null) return true;

    final rows =
        await _client.from('users').select().eq('id', id).limit(1)
            as List<dynamic>;
    if (rows.isEmpty) return false;

    final row = rows.first as Map<String, dynamic>;
    await _db
        .into(_db.users)
        .insertOnConflictUpdate(
          UsersCompanion.insert(
            id: row['id'] as String,
            displayName: row['display_name'] as String,
            profilePhoto: Value(row['profile_photo'] as String?),
            createdAt:
                DateTime.tryParse(row['created_at'] as String? ?? '')
                    ?.toLocal() ??
                DateTime.now(),
          ),
        );
    return true;
  }

  /// Writes one server animal into the local database.
  ///
  /// Returns whether anything changed, so an idle sync can say so.
  Future<bool> _mergeAnimal(Map<String, dynamic> row) async {
    final id = row['id'] as String;

    // Refused on the way IN as well as on the way out. A server that somehow
    // holds an `a12` must not be able to overwrite this device's own seeded
    // animal, and the same guard catches it from either direction.
    if (SyncIdentity.isSeedAnimal(id)) return false;

    // Species arrive as reference data the device already has. An animal
    // naming a species this build has never heard of is skipped rather than
    // inserted: the field guide groups by species, and a dangling id would
    // put it on a shelf that does not exist.
    final speciesId = row['species_id'] as String;
    final known = await (_db.select(
      _db.speciesTable,
    )..where((s) => s.id.equals(speciesId))).getSingleOrNull();
    if (known == null) return false;

    // The local photo path is never overwritten by the server's.
    //
    // They are different KINDS of path: the device holds an absolute file
    // path, the server holds a bucket key. Taking the server's value clobbers
    // the only one this phone can actually open — and the symptom is the
    // user's own discoveries losing their photos on their own device, after a
    // sync that reported success. Found by looking at the field guide after
    // the first pull.
    final local = await (_db.select(
      _db.animals,
    )..where((a) => a.id.equals(id))).getSingleOrNull();

    await _db
        .into(_db.animals)
        .insertOnConflictUpdate(
          AnimalsCompanion.insert(
            id: id,
            name: row['name'] as String,
            speciesId: speciesId,
            primaryPhoto: PhotoPath.resolve(
              local: local?.primaryPhoto,
              remote: row['primary_photo'] as String?,
            ),
            createdBy: row['created_by'] as String,
            approxLat: (row['approx_lat'] as num).toDouble(),
            approxLng: (row['approx_lng'] as num).toDouble(),
            discoveryPlace: Value(row['discovery_place'] as String?),
            lastSeenAt: DateTime.parse(row['last_seen_at'] as String).toLocal(),
            createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
          ),
        );
    return true;
  }

  /// Sends one photo's bytes to Storage.
  ///
  /// `upsert: true` so a retry after an ambiguous failure overwrites rather
  /// than colliding — the same reasoning as the rows' upsert, and the reason
  /// the path is derived from ids rather than randomised.
  Future<void> _uploadPhoto({
    required String localPath,
    required String storagePath,
  }) async {
    final file = File(localPath);
    if (!await file.exists()) {
      // Permanent. The discovery is already on the server; what is missing is
      // the picture, and no amount of retrying brings a deleted file back.
      throw StateError('photo is gone from the device: $localPath');
    }

    await _client.storage
        .from(PhotoPath.bucket)
        .upload(
          storagePath,
          file,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: true,
          ),
        );
  }

  /// cos(latitude), clamped so a pole cannot divide by zero.
  static double _cosLatitude(double degrees) {
    final c = math.cos(degrees * math.pi / 180).abs();
    return c < 0.01 ? 0.01 : c;
  }
}
