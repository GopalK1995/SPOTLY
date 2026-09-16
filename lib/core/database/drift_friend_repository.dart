import 'package:drift/drift.dart';
import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/friend_repository.dart';

import 'app_database.dart';
import 'sync_outbox_writer.dart';

class DriftFriendRepository implements FriendRepository {
  final AppDatabase _db;
  late final SyncOutboxWriter _outbox = SyncOutboxWriter(_db);

  DriftFriendRepository(this._db);

  /// Written already accepted.
  ///
  /// There is still no request flow: accepting needs the other person's device
  /// to see the request, and until Phase 8's pull runs on both sides there is
  /// nobody to accept. `pending` stays available for when there is.
  static const _status = 'accepted';

  @override
  Future<List<Friend>> friendsOf(String userId) async {
    final rows =
        await (_db.select(_db.friends)
              ..where((f) => f.userId.equals(userId))
              ..orderBy([(f) => OrderingTerm.asc(f.createdAt)]))
            .get();

    final users = {for (final u in await _db.select(_db.users).get()) u.id: u};

    final out = <Friend>[];
    for (final row in rows) {
      final u = users[row.friendUserId];
      // A friendship pointing at a user row that is gone is dropped rather
      // than rendered as a blank. It cannot happen today; it is one migration
      // away from being able to.
      if (u == null) continue;
      out.add(
        Friend(
          id: row.id,
          user: SpotlyUser(
            id: u.id,
            displayName: u.displayName,
            photoUrl: u.profilePhoto,
            createdAt: u.createdAt,
          ),
          since: row.createdAt,
        ),
      );
    }
    return out;
  }

  @override
  Future<List<SpotlyUser>> addable(String userId) async {
    final already =
        (await (_db.select(
              _db.friends,
            )..where((f) => f.userId.equals(userId))).get())
            .map((f) => f.friendUserId)
            .toSet();

    final rows = await (_db.select(
      _db.users,
    )..orderBy([(u) => OrderingTerm.asc(u.displayName)])).get();

    return [
      for (final u in rows)
        if (u.id != userId && !already.contains(u.id))
          SpotlyUser(
            id: u.id,
            displayName: u.displayName,
            photoUrl: u.profilePhoto,
            createdAt: u.createdAt,
          ),
    ];
  }

  @override
  Future<void> add(String userId, String friendUserId) async {
    // A deterministic id, so adding twice collides rather than duplicating.
    //
    // `insertOnConflictUpdate` rather than read-then-write: two taps landing in
    // the same frame would both pass an existence check and both insert. The
    // same trap Phase 3's double-publish guard and Phase 4's confirm guard
    // were written for.
    final id = '$userId:$friendUserId';
    final now = DateTime.now();

    await _db.transaction(() async {
      await _db
          .into(_db.friends)
          .insertOnConflictUpdate(
            FriendsCompanion.insert(
              id: id,
              userId: userId,
              friendUserId: friendUserId,
              status: _status,
              createdAt: now,
            ),
          );

      // Queued in the same transaction as the write, like every other local
      // change since Phase 8. Without this a friendship was purely local:
      // the other person never learned they had been added, which is most of
      // what a friendship is for.
      //
      // The outbox refuses seeded people on its own, so befriending Arun still
      // works locally and still never reaches the server.
      await _outbox.friendship(
        id: id,
        userId: userId,
        friendUserId: friendUserId,
        status: _status,
        createdAt: now,
      );
    });
  }
}
