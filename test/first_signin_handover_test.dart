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

  test('does not claim seeded animals', () async {
    // Inverted in Phase 5. The handover used to reassign these so that
    // "animals I discovered" was not empty; the collection now starts empty on
    // purpose, and handing you thirty animals you did not find is the thing it
    // exists to avoid.
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final animals = await db.select(db.animals).get();
    expect(animals, hasLength(30));
    expect(
      animals.any((a) => a.createdBy == 'sb-uuid-1'),
      isFalse,
      reason: 'a claimed animal appears in a collection that did not earn it',
    );

    await db.close();
  });

  test('does not claim seeded sightings', () async {
    // Inverted alongside the animals. Phase 4 added this to close an ordering
    // trap: seeded sightings pointed at a placeholder with no user row. Phase
    // 5 closes it at the source instead -- the seed writes a real discoverer,
    // so there is nothing left to reassign.
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final mine = await (db.select(
      db.sightings,
    )..where((s) => s.userId.equals('sb-uuid-1'))).get();
    expect(mine, isEmpty);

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

  test('a second sign-in does not steal the first user discoveries', () async {
    // Rewritten in Phase 5. It used to assert that every seeded animal stayed
    // on Alice, which only held while the handover claimed them. The intent
    // survives, so the test now gives Alice a real discovery of her own --
    // the only kind she has now -- and checks Bob cannot take it.
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    await db
        .into(db.animals)
        .insert(
          AnimalsCompanion.insert(
            id: 'a-alice',
            name: 'Alice find',
            speciesId: 's1',
            primaryPhoto: 'assets/mock/dog.jpg',
            createdBy: 'sb-uuid-1',
            approxLat: 12.9,
            approxLng: 77.5,
            lastSeenAt: DateTime(2026, 9, 1),
            createdAt: DateTime(2026, 9, 1),
          ),
        );

    await FirstSignInHandover(db).run(
      SpotlyUser(
        id: 'sb-uuid-2',
        displayName: 'Bob',
        createdAt: DateTime(2026, 9, 1),
      ),
    );

    final hers = await (db.select(
      db.animals,
    )..where((a) => a.id.equals('a-alice'))).getSingle();
    expect(hers.createdBy, 'sb-uuid-1');

    final bobs = await (db.select(
      db.animals,
    )..where((a) => a.createdBy.equals('sb-uuid-2'))).get();
    expect(bobs, isEmpty, reason: 'Bob has discovered nothing yet');

    await db.close();
  });
}
