import 'package:drift/drift.dart';

import '../../shared/models/spotly_user.dart';
import '../../shared/repositories/sign_in_handover.dart';
import '../database/app_database.dart';

/// Runs once, the first time a real user signs in on this device.
///
/// The Phase 0 seed writes 30 animals owned by [seedOwnerId] and no user row
/// at all, so that owner id points at nothing. This creates the real user row
/// and moves those animals onto it — without which Phase 5's "animals I
/// discovered" collection would be empty for every user.
///
/// Since Phase 4 it moves the seeded *sightings* as well: the backfill writes
/// each animal's discovery against the same placeholder, and the animal card
/// names whoever recorded that first sighting.
class FirstSignInHandover implements SignInHandover {
  /// The placeholder `createdBy` written by `seedIfEmpty`.
  static const seedOwnerId = 'u1';

  final AppDatabase _db;
  const FirstSignInHandover(this._db);

  @override
  Future<void> run(SpotlyUser user) async {
    final existing = await (_db.select(
      _db.users,
    )..where((u) => u.id.equals(user.id))).getSingleOrNull();

    // Already handed over on this device. Returning early — rather than
    // upserting — is what stops a later session restore from overwriting
    // the original createdAt.
    if (existing != null) return;

    await _db.transaction(() async {
      await _db
          .into(_db.users)
          .insert(
            UsersCompanion.insert(
              id: user.id,
              displayName: user.displayName,
              profilePhoto: Value(user.photoUrl),
              createdAt: user.createdAt,
            ),
          );

      // Scoped to the placeholder owner rather than a blanket update, so a
      // second user signing in finds nothing left to claim.
      await (_db.update(_db.animals)
            ..where((a) => a.createdBy.equals(seedOwnerId)))
          .write(AnimalsCompanion(createdBy: Value(user.id)));

      // Sightings are seeded data too, since Phase 4's backfill. `seedIfEmpty`
      // runs before anyone signs in, so each animal's discovery is attributed
      // to the placeholder owner. Reassigning animals but not sightings would
      // leave the card's "first discovered by" pointing at a user row that
      // never existed.
      await (_db.update(_db.sightings)
            ..where((s) => s.userId.equals(seedOwnerId)))
          .write(SightingsCompanion(userId: Value(user.id)));

      await _db
          .into(_db.syncState)
          .insertOnConflictUpdate(
            SyncStateCompanion.insert(
              entity: 'seed_handover',
              lastSyncedAt: Value(DateTime.now()),
            ),
          );
    });
  }
}
