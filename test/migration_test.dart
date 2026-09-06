import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';

/// Builds a genuine version-1 database on disk.
///
/// Created from the current schema with Phase 5's two columns removed and
/// `user_version` stamped back to 1, rather than by hand-writing eleven
/// CREATE TABLE statements that would then have to be maintained forever.
///
/// The limitation, written down so the next migration knows: this only
/// reproduces a previous version that differs by *columns*. A future migration
/// that adds, drops or renames a table needs drift's schema-dump tooling
/// instead.
Future<void> _writeVersion1(File file) async {
  final db = AppDatabase.forTesting(NativeDatabase(file));

  // Forces the schema to be created before we alter it.
  await db.customStatement('SELECT 1');

  await db.customStatement('ALTER TABLE species_table DROP COLUMN group_name');
  await db.customStatement('ALTER TABLE animals DROP COLUMN discovery_place');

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

void main() {
  late Directory tmp;
  late File file;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spotly_migration');
    file = File('${tmp.path}/spotly.sqlite');
  });

  tearDown(() => tmp.deleteSync(recursive: true));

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
    expect(version.data.values.first, 2);

    await db.close();
  });
}
