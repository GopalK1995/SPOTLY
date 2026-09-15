import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_collection_repository.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

import 'support/collection_fixtures.dart';

void main() {
  test('a new user has discovered nothing', () async {
    // Section 1's decision, asserted: 30 seeded animals exist and none of them
    // are mine.
    final db = await seededDbWithMe();
    final s = await DriftCollectionRepository(db).summary(me);

    expect(s.discovered, 0);
    expect(s.shelves, isEmpty);
    expect(s.isEmpty, isTrue);
    expect(s.areasExplored, 0);

    await db.close();
  });

  test(
    'the total species count comes from the catalogue, not my finds',
    () async {
      // "4 of 18" -- the denominator is every species that exists.
      final db = await seededDbWithMe();
      final s = await DriftCollectionRepository(db).summary(me);

      expect(s.speciesCollected, 0);
      expect(s.speciesTotal, 18);

      await db.close();
    },
  );

  test('discoveries land on the shelf their species names', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1'); // Street Dog -> Dog
    await discover(db, id: 'a-2', speciesId: 's2'); // House Cat  -> Cat
    await discover(db, id: 'a-3', speciesId: 's3'); // House Crow -> Bird

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.discovered, 3);
    expect(s.shelves.map((sh) => sh.name), containsAll(['Dog', 'Cat', 'Bird']));
    expect(
      s.shelves.firstWhere((sh) => sh.name == 'Dog').animals.single.id,
      'a-1',
    );

    await db.close();
  });

  test('shelves group by groupName, not the taxonomic category', () async {
    // A street dog and a cow are both Mammals and belong apart. This is the
    // whole reason the column was added.
    final db = await seededDbWithMe();
    await discover(db, id: 'a-dog', speciesId: 's1'); // Mammal / Dog
    await discover(db, id: 'a-cow', speciesId: 's9'); // Mammal / Other

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.shelves.map((sh) => sh.name), containsAll(['Dog', 'Other']));
    expect(s.shelves.every((sh) => sh.name != 'Mammal'), isTrue);

    await db.close();
  });

  test('another user discoveries are not mine', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-mine', speciesId: 's1');
    await discover(db, id: 'a-theirs', speciesId: 's1', owner: 'seed-u-arun');

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.discovered, 1);
    expect(s.shelves.single.animals.single.id, 'a-mine');

    await db.close();
  });

  test('areas count distinct places and ignore the unplaced', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1', place: 'Basavanagudi');
    await discover(db, id: 'a-2', speciesId: 's2', place: 'Basavanagudi');
    await discover(db, id: 'a-3', speciesId: 's3', place: 'Jayanagar');
    await discover(db, id: 'a-4', speciesId: 's4'); // captured offline

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.discovered, 4);
    expect(
      s.areasExplored,
      2,
      reason: 'two distinct places; the unplaced one counts toward neither',
    );

    await db.close();
  });

  test('the same species twice is one species collected', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1');
    await discover(db, id: 'a-2', speciesId: 's1');

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.discovered, 2);
    expect(s.speciesCollected, 1);

    await db.close();
  });

  test('rarity is counted per tier', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1'); // common
    await discover(db, id: 'a-2', speciesId: 's7'); // Kingfisher, rare

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.rarity[RarityTier.common], 1);
    expect(s.rarity[RarityTier.rare], 1);
    expect(
      s.rarity[RarityTier.legendary],
      0,
      reason: 'every tier present, so the breakdown renders a full row',
    );

    await db.close();
  });

  test(
    'a species with no shelf falls back to Other, not off the screen',
    () async {
      // A migrated database that has not re-seeded has null groupName.
      final db = await seededDbWithMe();
      await (db.update(db.speciesTable)..where((s) => s.id.equals('s1'))).write(
        const SpeciesTableCompanion(groupName: Value(null)),
      );
      await discover(db, id: 'a-1', speciesId: 's1');

      final s = await DriftCollectionRepository(db).summary(me);
      expect(s.discovered, 1);
      expect(s.shelves.single.name, 'Other');

      await db.close();
    },
  );

  test('shelves are ordered, so the screen does not reshuffle', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's3'); // Bird
    await discover(db, id: 'a-2', speciesId: 's1'); // Dog

    final repo = DriftCollectionRepository(db);
    final first = await repo.summary(me);
    final second = await repo.summary(me);

    expect(
      first.shelves.map((s) => s.name).toList(),
      second.shelves.map((s) => s.name).toList(),
    );
    expect(first.shelves.map((s) => s.name).toList(), [
      'Dog',
      'Bird',
    ], reason: 'the fixed order, not insertion order');

    await db.close();
  });
}
