import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';

/// Builds a genuine version-1 database on disk.
///
/// Created from the current schema with Phase 5's two columns removed and
/// `user_version` stamped back to 1, rather than by hand-writing eleven
/// CREATE TABLE statements that would then have to be maintained forever.
///
/// The limitation, written down so the next migration knows: this only
/// reproduces a previous version that differs by *columns* and whole tables.
/// A migration that RENAMES a column or changes a type needs drift's
/// schema-dump tooling instead.
Future<void> _writeVersion1(File file) async {
  final db = AppDatabase.forTesting(NativeDatabase(file));

  // Forces the schema to be created before we alter it.
  await db.customStatement('SELECT 1');

  await db.customStatement('ALTER TABLE species_table DROP COLUMN group_name');
  await db.customStatement('ALTER TABLE animals DROP COLUMN discovery_place');
  // Phase 8's outbox did not exist at version 1 either.
  await db.customStatement('DROP TABLE sync_outbox');
  // Nor did the gamification ledger. Dropped here rather than in each test
  // so the v1 fixture really is version 1 -- leaving them in place makes
  // every "the migration created it" assertion pass vacuously.
  await db.customStatement('DROP TABLE reward_ledger');
  await db.customStatement('DROP TABLE daily_activity');
  await db.customStatement('DROP TABLE quests');

  // A row that predates the migration, so we can prove data survives it.
  await db.customStatement(
    "INSERT INTO species_table (id, name, category, rarity, icon, active) "
    "VALUES ('s-old', 'Old Species', 'Mammal', 'common', 'paw', 1)",
  );

  await db.customStatement('PRAGMA user_version = 1');
  await db.close();
}

/// The column names SQLite actually has for [table].
///
/// Asked directly rather than inferred from a SELECT. A *nullable* Drift
/// column that is missing from the schema entirely still maps to null on read,
/// so `expect(row.groupName, isNull)` passes whether the migration ran or not.
/// Found by mutation: disabling the migration left that assertion green.
Future<Set<String>> _columns(AppDatabase db, String table) async {
  final rows = await db.customSelect('PRAGMA table_info($table)').get();
  return rows.map((r) => r.data['name'] as String).toSet();
}

/// Whether SQLite actually has [table].
///
/// Asked of `sqlite_master` for the same reason [_columns] asks PRAGMA: a
/// SELECT against a missing table throws, and a test that catches the throw
/// proves nothing about which of the many ways it could have thrown happened.
Future<bool> _hasTable(AppDatabase db, String table) async {
  final rows = await db
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
        variables: [Variable<String>(table)],
      )
      .get();
  return rows.isNotEmpty;
}

void main() {
  late Directory tmp;
  late File file;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spotly_migration');
    file = File('${tmp.path}/spotly.sqlite');
  });

  // Windows holds the sqlite file open briefly after close, and a failed
  // delete in tearDown masks the real failure with a PathAccessException.
  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // The temp directory is the OS's problem now.
    }
  });

  test('a version-1 database gains both columns', () async {
    await _writeVersion1(file);

    final db = AppDatabase.forTesting(NativeDatabase(file));

    expect(await _columns(db, 'species_table'), contains('group_name'));
    expect(await _columns(db, 'animals'), contains('discovery_place'));

    await db.close();
  });

  test('the migration keeps the rows that predate it', () async {
    await _writeVersion1(file);

    final db = AppDatabase.forTesting(NativeDatabase(file));

    final species = await db.select(db.speciesTable).getSingle();
    expect(species.id, 's-old');
    expect(species.name, 'Old Species');
    expect(species.groupName, isNull, reason: 'nothing has set it yet');

    await db.close();
  });

  test('the upgraded database accepts the new columns', () async {
    await _writeVersion1(file);
    final db = AppDatabase.forTesting(NativeDatabase(file));

    await (db.update(db.speciesTable)..where((s) => s.id.equals('s-old')))
        .write(const SpeciesTableCompanion(groupName: Value('Dog')));

    await db
        .into(db.animals)
        .insert(
          AnimalsCompanion.insert(
            id: 'a-new',
            name: 'Post-migration',
            speciesId: 's-old',
            primaryPhoto: 'assets/mock/dog.jpg',
            createdBy: 'u-x',
            approxLat: 12.9,
            approxLng: 77.5,
            lastSeenAt: DateTime(2026, 9, 5),
            createdAt: DateTime(2026, 9, 5),
            discoveryPlace: const Value('Basavanagudi'),
          ),
        );

    expect((await db.select(db.speciesTable).getSingle()).groupName, 'Dog');
    expect(
      (await db.select(db.animals).getSingle()).discoveryPlace,
      'Basavanagudi',
    );

    await db.close();
  });

  test('a fresh database is created at the current version', () async {
    // onCreate must not be skipped by the presence of onUpgrade -- a new
    // install has to get both columns without any migration running.
    final db = AppDatabase.forTesting(NativeDatabase(file));
    await db.customStatement('SELECT 1');

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.first, 4);

    await db.close();
  });

  test('upgrading from 1 creates the sync outbox', () async {
    // Phase 8 adds a whole table rather than a column, so the check is against
    // sqlite_master. An install that skipped Phase 5 entirely still has to
    // arrive at version 3 with the outbox present, or its first capture is
    // written locally and queued nowhere -- lost silently, which is the worst
    // shape a sync bug can take.
    await _writeVersion1(file);

    // Checked through a RAW sqlite handle, not through drift. Drift opens
    // lazily and runs migrations on first query, so asking it whether the
    // table exists is what CREATES the table -- the precondition would assert
    // the opposite of what it meant and pass anyway.
    final raw = sqlite3.open(file.path);
    final before = raw.select(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='sync_outbox'",
    );
    raw.close();
    expect(before, isEmpty, reason: 'version 1 must not have the outbox');

    final db = AppDatabase.forTesting(NativeDatabase(file));
    await db.customSelect('SELECT 1').get();

    expect(await _hasTable(db, 'sync_outbox'), isTrue);
    expect(
      await _columns(db, 'sync_outbox'),
      containsAll(['id', 'entity', 'entity_id', 'op', 'payload', 'attempts']),
    );
    await db.close();
  });

  test('upgrading from 1 creates the gamification ledger', () async {
    // Same shape as the outbox check, same reason: three new tables, and an
    // upgrade that skipped them would give a user whose XP silently cannot be
    // recorded. The streak would read zero every morning forever, and the
    // only symptom is a profile that never advances.
    await _writeVersion1(file);

    final raw = sqlite3.open(file.path);
    final before = raw.select(
      "SELECT name FROM sqlite_master WHERE type='table' "
      "AND name IN ('reward_ledger','daily_activity','quests')",
    );
    raw.close();
    expect(before, isEmpty, reason: 'version 1 must not have the ledger');

    final db = AppDatabase.forTesting(NativeDatabase(file));
    await db.customSelect('SELECT 1').get();

    expect(await _hasTable(db, 'reward_ledger'), isTrue);
    expect(await _hasTable(db, 'daily_activity'), isTrue);
    expect(await _hasTable(db, 'quests'), isTrue);

    expect(
      await _columns(db, 'reward_ledger'),
      containsAll(['id', 'user_id', 'currency', 'amount', 'reason', 'ref_id']),
    );
    expect(
      await _columns(db, 'daily_activity'),
      containsAll(['user_id', 'day', 'finds', 'confirms']),
    );
    await db.close();
  });
}
