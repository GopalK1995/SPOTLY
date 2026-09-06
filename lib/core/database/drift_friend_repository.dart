import 'package:drift/drift.dart';
import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/friend_repository.dart';

import 'app_database.dart';

class DriftFriendRepository implements FriendRepository {
  final AppDatabase _db;
  DriftFriendRepository(this._db);

  /// There is no request flow — nobody exists to accept one — so a friendship
  /// is written already accepted. The column has been NOT NULL since Phase 0
  /// and nothing had ever written it; `pending` stays available for the real
  /// implementation Phase 8 brings.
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
    await _db
        .into(_db.friends)
        .insertOnConflictUpdate(
          FriendsCompanion.insert(
            id: '$userId:$friendUserId',
            userId: userId,
            friendUserId: friendUserId,
            status: _status,
            createdAt: DateTime.now(),
          ),
        );
  }
}
