import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_friend_repository.dart';

import 'support/collection_fixtures.dart';

void main() {
  test('everyone seeded is addable, and nobody is a friend yet', () async {
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);

    expect(await repo.friendsOf(me), isEmpty);

    final addable = await repo.addable(me);
    expect(addable, hasLength(4));
    expect(addable.every((u) => u.id.startsWith('seed-u-')), isTrue);

    await db.close();
  });

  test('I am not addable to myself', () async {
    final db = await seededDbWithMe();
    final addable = await DriftFriendRepository(db).addable(me);
    expect(addable.any((u) => u.id == me), isFalse);

    await db.close();
  });

  test('adding moves someone from addable to friends', () async {
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);

    await repo.add(me, 'seed-u-arun');

    final friends = await repo.friendsOf(me);
    expect(friends, hasLength(1));
    expect(friends.single.user.displayName, 'Arun');

    final addable = await repo.addable(me);
    expect(addable, hasLength(3));
    expect(addable.any((u) => u.id == 'seed-u-arun'), isFalse);

    await db.close();
  });

  test('adding twice does not duplicate the friendship', () async {
    // Two taps on a slow device, or a rebuild that re-fires the callback.
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);

    await repo.add(me, 'seed-u-arun');
    await repo.add(me, 'seed-u-arun');

    expect(await repo.friendsOf(me), hasLength(1));
    await db.close();
  });

  test(
    'a friendship carries a status, because the column requires one',
    () async {
      // `friends.status` has been NOT NULL since Phase 0 and nothing had ever
      // written it. An insert with no status throws.
      final db = await seededDbWithMe();
      await DriftFriendRepository(db).add(me, 'seed-u-arun');

      final row = await db.select(db.friends).getSingle();
      expect(row.status, 'accepted');
      expect(row.userId, me);
      expect(row.friendUserId, 'seed-u-arun');

      await db.close();
    },
  );

  test('another user friendships are not mine', () async {
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);

    await repo.add('seed-u-priya', 'seed-u-arun');

    expect(await repo.friendsOf(me), isEmpty);
    expect(await repo.friendsOf('seed-u-priya'), hasLength(1));

    await db.close();
  });

  test('a seeded friendship is not syncable, and nothing stores that', () async {
    // Definition of done item 12. Phase 8 must never upload four people who do
    // not exist, and the rule that stops it is derived from the row rather
    // than written beside it.
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);
    await repo.add(me, 'seed-u-arun');

    expect((await repo.friendsOf(me)).single.syncable, isFalse);

    // The table has no column that could disagree with that.
    final columns =
        (await db.customSelect("PRAGMA table_info('friends')").get())
            .map((r) => r.data['name'] as String)
            .toSet();
    expect(columns, {
      'id',
      'user_id',
      'friend_user_id',
      'status',
      'created_at',
    });

    await db.close();
  });

  test('a friendship with a real person would be syncable', () async {
    // The other half of the rule: it must distinguish, not just always say no.
    final db = await seededDbWithMe();
    await db
        .into(db.users)
        .insert(
          UsersCompanion.insert(
            id: 'sb-real-person',
            displayName: 'Someone Real',
            createdAt: DateTime(2026, 9, 1),
          ),
        );
    final repo = DriftFriendRepository(db);
    await repo.add(me, 'sb-real-person');

    expect((await repo.friendsOf(me)).single.syncable, isTrue);
    await db.close();
  });

  test('friends come back in a stable order', () async {
    // The tab must not reshuffle between reads.
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);
    await repo.add(me, 'seed-u-rahul');
    await repo.add(me, 'seed-u-arun');

    final first = (await repo.friendsOf(me)).map((f) => f.user.id).toList();
    final second = (await repo.friendsOf(me)).map((f) => f.user.id).toList();
    expect(first, second);

    await db.close();
  });
}
