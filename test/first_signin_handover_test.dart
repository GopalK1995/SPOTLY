import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/auth/first_signin_handover.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/spotly_user.dart';

final _alice = SpotlyUser(
  id: 'sb-uuid-1',
  displayName: 'Alice',
  photoUrl: 'https://example.com/a.jpg',
  createdAt: DateTime(2026, 8, 24),
);

Future<AppDatabase> _seededDb() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  return db;
}

void main() {
  test('creates the local user row from the signed-in user', () async {
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    // Not "users has length 1" any more: Phase 4's backfill writes four
    // invented discoverers before anyone signs in. What matters is that the
    // real user's row is there and correct.
    final me = await (db.select(
      db.users,
    )..where((u) => u.id.equals('sb-uuid-1'))).getSingle();
    expect(me.displayName, 'Alice');
    expect(me.profilePhoto, 'https://example.com/a.jpg');

    await db.close();
  });

  test('reassigns every seeded animal off the placeholder owner', () async {
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final animals = await db.select(db.animals).get();
    expect(animals, hasLength(30));
    expect(animals.every((a) => a.createdBy == 'sb-uuid-1'), isTrue);
    expect(
      animals.any((a) => a.createdBy == FirstSignInHandover.seedOwnerId),
      isFalse,
    );

    await db.close();
  });

  test('the handover also reassigns seeded sightings', () async {
    // seedIfEmpty runs before sign-in, so each animal's backfilled discovery
    // is attributed to the placeholder owner. Reassigning animals but not
    // sightings would leave the card's "first discovered by" pointing at a
    // user row that never existed.
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final orphaned = await (db.select(
      db.sightings,
    )..where((s) => s.userId.equals(FirstSignInHandover.seedOwnerId))).get();
    expect(orphaned, isEmpty);

    final mine = await (db.select(
      db.sightings,
    )..where((s) => s.userId.equals('sb-uuid-1'))).get();
    expect(mine, hasLength(30), reason: 'one discovery per seeded animal');

    await db.close();
  });

  test('records the handover in sync_state', () async {
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final rows = await db.select(db.syncState).get();
    expect(rows.map((r) => r.entity), contains('seed_handover'));
    expect(
      rows.firstWhere((r) => r.entity == 'seed_handover').lastSyncedAt,
      isNotNull,
    );

    await db.close();
  });

  test(
    'running twice does not duplicate the user or rewrite createdAt',
    () async {
      final db = await _seededDb();
      final handover = FirstSignInHandover(db);

      await handover.run(_alice);

      // Same account, but the caller hands us a later createdAt — as Supabase
      // would on a subsequent session restore. The original row must win: this
      // is what makes the early-return load-bearing, and what fails if someone
      // "simplifies" the guard away into a bare upsert.
      await handover.run(
        SpotlyUser(
          id: 'sb-uuid-1',
          displayName: 'Alice Renamed',
          createdAt: DateTime(2027, 1, 1),
        ),
      );

      // Scoped to this account: Phase 4's backfill writes four invented
      // discoverers, so a bare row count no longer says anything about
      // duplication. The createdAt and displayName assertions are the ones
      // that fail if the guard is "simplified" into an upsert.
      final mine = await (db.select(
        db.users,
      )..where((u) => u.id.equals('sb-uuid-1'))).get();
      expect(mine, hasLength(1));
      expect(mine.single.displayName, 'Alice');
      expect(mine.single.createdAt, DateTime(2026, 8, 24));

      await db.close();
    },
  );

  test('does not touch animals a different user already owns', () async {
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    await FirstSignInHandover(db).run(
      SpotlyUser(
        id: 'sb-uuid-2',
        displayName: 'Bob',
        createdAt: DateTime(2026, 9, 1),
      ),
    );

    final animals = await db.select(db.animals).get();
    expect(
      animals.every((a) => a.createdBy == 'sb-uuid-1'),
      isTrue,
      reason: 'Bob signing in must not steal Alice\'s discoveries',
    );

    await db.close();
  });
}
