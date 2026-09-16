import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_friend_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/core/database/sync_outbox_writer.dart';

const _me = 'a1b2c3d4-0000-4000-8000-000000000001';
const _them = 'bbbbbbbb-0000-4000-8000-000000000002';

Future<AppDatabase> _db() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  for (final (id, name) in [(_me, 'Krishna'), (_them, 'Neighbour')]) {
    await db
        .into(db.users)
        .insert(
          UsersCompanion.insert(
            id: id,
            displayName: name,
            createdAt: DateTime(2026, 9, 1),
          ),
        );
  }
  addTearDown(db.close);
  return db;
}

void main() {
  test('adding a real person queues the friendship', () async {
    // Until this, a friendship was purely local: the other person never
    // learned they had been added, which is most of what a friendship is for.
    final db = await _db();
    await DriftFriendRepository(db).add(_me, _them);

    final queued = await SyncOutboxWriter(db).pending();
    expect(queued.single.entity, 'friendship');
    expect(queued.single.entityId, '$_me:$_them');
    expect(queued.single.payload, contains(_them));
  });

  test('the friendship is still written locally', () async {
    // Queuing must not replace the local write. The Friends tab reads the
    // device, and waiting for a server round trip to show a friend you just
    // added would make the app feel broken on a train.
    final db = await _db();
    await DriftFriendRepository(db).add(_me, _them);

    final friends = await DriftFriendRepository(db).friendsOf(_me);
    expect(friends.single.user.id, _them);
  });

  test('befriending a seeded discoverer never leaves the device', () async {
    // Arun is a row the seeder wrote. Pushing a friendship to him would point
    // at a user that does not exist on the server.
    final db = await _db();
    await DriftFriendRepository(db).add(_me, 'seed-u-arun');

    expect(await SyncOutboxWriter(db).pending(), isEmpty);
    // And it still works locally, which is the whole point of seeding them.
    expect(
      (await DriftFriendRepository(db).friendsOf(_me)).single.user.displayName,
      'Arun',
    );
  });

  test('adding the same person twice queues one row', () async {
    final db = await _db();
    final repo = DriftFriendRepository(db);
    await repo.add(_me, _them);
    await repo.add(_me, _them);

    expect(await SyncOutboxWriter(db).pending(), hasLength(1));
    expect(await repo.friendsOf(_me), hasLength(1));
  });
}
