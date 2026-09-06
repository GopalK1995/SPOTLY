import 'package:drift/drift.dart';

import '../../shared/models/spotly_user.dart';
import '../../shared/repositories/sign_in_handover.dart';
import '../database/app_database.dart';

/// Creates the local user row the first time someone signs in on this device.
///
/// It used to also reassign the seeded animals and sightings onto the new
/// user, so that "animals I discovered" was not empty. Phase 5 removed that:
/// the collection contains only what you captured yourself, and handing you
/// thirty animals you did not find is the thing it exists to avoid. Seeded
/// data belongs to the seeded discoverers now, written that way by
/// `seedIfEmpty`, so there is nothing left to claim.
///
/// The early return is still load-bearing — it stops a later session restore
/// from overwriting the original `createdAt`.
class FirstSignInHandover implements SignInHandover {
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
