import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_collection_repository.dart';
import 'package:spotly/core/database/drift_friend_repository.dart';

import 'support/collection_fixtures.dart';

Future<void> _confirm(
  AppDatabase db,
  String id, {
  String animalId = 'a1',
}) async {
  await db
      .into(db.sightings)
      .insert(
        SightingsCompanion.insert(
          id: id,
          animalId: animalId,
          userId: me,
          lat: 12.9,
          lng: 77.5,
          healthObservation: const Value(null),
          observedAt: DateTime(2026, 9, 1),
          createdAt: DateTime(2026, 9, 1),
        ),
      );
}

void main() {
  test('a new user has earned nothing but sees all seven', () async {
    final db = await seededDbWithMe();
    final badges = await DriftCollectionRepository(db).badges(me);

    expect(badges, hasLength(7));
    expect(badges.every((b) => !b.earned), isTrue);
    await db.close();
  });

  test('one discovery earns First Spot', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1');

    final badges = await DriftCollectionRepository(db).badges(me);
    final first = badges.firstWhere((b) => b.id == 'b-first-spot');
    expect(first.earned, isTrue);
    expect(first.progress, 1);
    expect(first.target, 1);

    await db.close();
  });

  test('Collector shows progress toward 25', () async {
    final db = await seededDbWithMe();
    for (var i = 0; i < 3; i++) {
      await discover(db, id: 'a-$i', speciesId: 's1');
    }

    final c = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((b) => b.id == 'b-collector');
    expect(c.earned, isFalse);
    expect(c.progress, 3);
    expect(c.target, 25);

    await db.close();
  });

  test('Bird Watcher counts the Bird shelf, not the Bird category', () async {
    // s3 House Crow and s7 Kingfisher are both shelf "Bird". A cow is a Mammal
    // and must not count toward it.
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's3');
    await discover(db, id: 'a-2', speciesId: 's7');
    await discover(db, id: 'a-3', speciesId: 's9'); // cow

    final b = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((x) => x.id == 'b-bird-watcher');
    expect(b.progress, 2);
    expect(b.target, 10);

    await db.close();
  });

  test('Rare Find needs a rare species', () async {
    final db = await seededDbWithMe();
    final repo = DriftCollectionRepository(db);

    await discover(db, id: 'a-1', speciesId: 's1'); // common
    var b = (await repo.badges(me)).firstWhere((x) => x.id == 'b-rare-find');
    expect(b.earned, isFalse);

    await discover(db, id: 'a-2', speciesId: 's7'); // Kingfisher, rare
    b = (await repo.badges(me)).firstWhere((x) => x.id == 'b-rare-find');
    expect(b.earned, isTrue);

    await db.close();
  });

  test('Explorer counts distinct places', () async {
    final db = await seededDbWithMe();
    const places = [
      'Basavanagudi',
      'Jayanagar',
      'Indiranagar',
      'Malleshwaram',
      'Koramangala',
    ];
    for (var i = 0; i < places.length; i++) {
      await discover(db, id: 'a-$i', speciesId: 's1', place: places[i]);
    }

    final b = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((x) => x.id == 'b-explorer');
    expect(b.progress, 5);
    expect(b.earned, isTrue);

    await db.close();
  });

  test('Community Helper counts sightings I recorded', () async {
    final db = await seededDbWithMe();
    await _confirm(db, 'sig-1');
    await _confirm(db, 'sig-2');

    final b = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((x) => x.id == 'b-community-helper');
    expect(b.progress, 2);
    expect(b.target, 25);

    await db.close();
  });

  test('Friend Finder is unearned but no longer locked', () async {
    // Inverted in Phase 6. It shipped locked in Phase 5 because friends did
    // not exist and a bar stuck at 0/10 with no way to move it reads as
    // broken. Friends exist now, so it is an ordinary unearned badge with a
    // goal you can actually walk toward.
    final db = await seededDbWithMe();
    final b = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((x) => x.id == 'b-friend-finder');
    expect(b.locked, isFalse);
    expect(b.earned, isFalse);
    expect(b.progress, 0);

    await db.close();
  });

  test('earning a badge records when, and re-reading does not move it', () async {
    // The date is written once. Re-reading must not revise it, or "earned 5
    // Sep" silently becomes "earned today" forever.
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1');
    final repo = DriftCollectionRepository(db);

    final first = (await repo.badges(
      me,
    )).firstWhere((b) => b.id == 'b-first-spot');
    expect(first.earnedAt, isNotNull);

    await Future<void>.delayed(const Duration(milliseconds: 5));
    final second = (await repo.badges(
      me,
    )).firstWhere((b) => b.id == 'b-first-spot');
    expect(second.earnedAt, first.earnedAt);

    await db.close();
  });

  test('a badge stays earned when its date row is missing', () async {
    // The asymmetry that makes storing the date safe: a lost row costs a date,
    // never a badge.
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1');
    final repo = DriftCollectionRepository(db);
    await repo.badges(me);

    await db.delete(db.userBadges).go();

    final again = (await repo.badges(
      me,
    )).firstWhere((b) => b.id == 'b-first-spot');
    expect(again.earned, isTrue, reason: 'derived from the data, not the row');

    await db.close();
  });

  test('badges are not earned on another user behalf', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1', owner: 'seed-u-arun');

    final b = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((x) => x.id == 'b-first-spot');
    expect(b.earned, isFalse);

    await db.close();
  });

  test('Friend Finder counts confirmations on friends animals', () async {
    // Unlocked in Phase 6. Phase 5 shipped it hardcoded locked, because
    // friends did not exist.
    final db = await seededDbWithMe();

    // Befriend whoever the seed gave a1 to, rather than assuming which of the
    // four it was -- that would break the next time the seed changes.
    final owner = (await (db.select(
      db.animals,
    )..where((a) => a.id.equals('a1'))).getSingle()).createdBy;
    await DriftFriendRepository(db).add(me, owner);

    await _confirm(db, 'sig-f1');
    await _confirm(db, 'sig-f2');

    final b = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((x) => x.id == 'b-friend-finder');
    expect(b.locked, isFalse);
    expect(b.progress, 2);
    expect(b.target, 10);

    await db.close();
  });

  test('a confirmation on a stranger animal does not count', () async {
    // No friendship at all: the same confirmation must count for nothing.
    final db = await seededDbWithMe();
    await _confirm(db, 'sig-x');

    final b = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((x) => x.id == 'b-friend-finder');
    expect(b.progress, 0);

    await db.close();
  });

  test('a confirmation on my own animal is not a friend discovery', () async {
    final db = await seededDbWithMe();
    final owner = (await (db.select(
      db.animals,
    )..where((a) => a.id.equals('a1'))).getSingle()).createdBy;
    await DriftFriendRepository(db).add(me, owner);

    await discover(db, id: 'a-mine', speciesId: 's1');
    await _confirm(db, 'sig-mine', animalId: 'a-mine');

    final b = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((x) => x.id == 'b-friend-finder');
    expect(b.progress, 0, reason: 'my own animal is not a friend discovery');

    await db.close();
  });
}
