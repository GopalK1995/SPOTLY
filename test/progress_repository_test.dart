import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_progress_repository.dart';
import 'package:spotly/shared/calendar_day.dart';
import 'package:spotly/shared/rewards.dart';

void main() {
  late AppDatabase db;
  late DriftProgressRepository repo;

  const me = 'a1b2c3d4-0000-4000-8000-000000000001';
  const dog = 'sp-dog';
  const cat = 'sp-cat';
  final today = CalendarDay.ymd(2026, 10, 28);
  final now = DateTime(2026, 10, 28, 18, 30);

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = DriftProgressRepository(db);
  });

  tearDown(() => db.close());

  /// Writes an animal row owned by [createdBy].
  Future<void> animalRow({
    required String id,
    required String speciesId,
    required String createdBy,
  }) => db.into(db.animals).insert(
    AnimalsCompanion.insert(
      id: id,
      name: 'Animal $id',
      speciesId: speciesId,
      createdBy: createdBy,
      approxLat: 12.97,
      approxLng: 77.59,
      primaryPhoto: '/tmp/$id.jpg',
      lastSeenAt: now,
      createdAt: now,
    ),
  );

  /// Puts [speciesId] in [me]'s guide: an animal of that species, plus a
  /// sighting of it by them.
  ///
  /// Both rows are needed. `_isFirstOfSpecies` goes through sightings
  /// deliberately -- a species first met by confirming somebody else's animal
  /// counts as held -- so an animal row on its own proves nothing.
  Future<void> alreadyHolds({
    required String speciesId,
    required String animalId,
  }) async {
    await animalRow(id: animalId, speciesId: speciesId, createdBy: me);
    await db.into(db.sightings).insert(
      SightingsCompanion.insert(
        id: 'old-sighting-$animalId',
        animalId: animalId,
        userId: me,
        lat: 12.97,
        lng: 77.59,
        healthObservation: const Value('healthy'),
        observedAt: now.subtract(const Duration(days: 30)),
        createdAt: now.subtract(const Duration(days: 30)),
      ),
    );
  }

  test('a fresh user has nothing, and nothing crashes', () async {
    final s = await repo.summaryFor(me, today: today);
    expect(s.xp, 0);
    expect(s.seeds, 0);
    expect(s.level, 1);
    expect(s.streak, 0);
    expect(s.bestStreak, 0);
    expect(s.activeToday, isFalse);
    expect(s.recentActive, isEmpty);
  });

  group('discoveries', () {
    test('a discovery of a species already held pays the base award', () async {
      await alreadyHolds(speciesId: dog, animalId: 'old-dog');

      await repo.recordDiscovery(
        userId: me,
        animalId: 'new-dog',
        speciesId: dog,
        day: today,
        at: now,
      );

      final s = await repo.summaryFor(me, today: today);
      expect(s.xp, Rewards.discoveryXp);
      expect(s.seeds, Rewards.discoverySeeds);
      expect(s.streak, 1);
      expect(s.activeToday, isTrue);
    });

    test('a first-of-species discovery pays the bonus on top', () async {
      await repo.recordDiscovery(
        userId: me,
        animalId: 'animal-1',
        speciesId: dog,
        day: today,
        at: now,
      );

      final s = await repo.summaryFor(me, today: today);
      expect(s.xp, Rewards.discoveryXp + Rewards.newSpeciesXp);
      expect(s.seeds, Rewards.discoverySeeds + Rewards.newSpeciesSeeds);
    });

    test('the new-species bonus is paid once per species, not per animal', () async {
      // Keyed by animal, this would pay the bonus again for every dog the
      // user ever found. The ledger id is the only thing preventing it.
      await repo.recordDiscovery(
        userId: me,
        animalId: 'dog-1',
        speciesId: dog,
        day: today,
        at: now,
      );
      await repo.recordDiscovery(
        userId: me,
        animalId: 'dog-2',
        speciesId: dog,
        day: today,
        at: now,
      );

      final bonuses = await (db.select(db.rewardLedger)
            ..where((r) => r.reason.equals(Rewards.reasonNewSpecies)))
          .get();
      expect(bonuses.length, 2, reason: 'one XP row and one seed row, not four');
    });

    test('a different species pays its own bonus', () async {
      await repo.recordDiscovery(
        userId: me,
        animalId: 'dog-1',
        speciesId: dog,
        day: today,
        at: now,
      );
      await repo.recordDiscovery(
        userId: me,
        animalId: 'cat-1',
        speciesId: cat,
        day: today,
        at: now,
      );

      final s = await repo.summaryFor(me, today: today);
      expect(s.xp, Rewards.discoveryXp * 2 + Rewards.newSpeciesXp * 2);
    });

    test('the answer does not depend on when it is called', () async {
      // The reason firstOfSpecies moved out of the caller. Here the animal
      // being recorded is ALREADY in the database, exactly as it is when the
      // capture flow awards XP after publishing. If the query counted it, the
      // bonus would silently stop being paid.
      await alreadyHolds(speciesId: dog, animalId: 'the-new-one');

      await repo.recordDiscovery(
        userId: me,
        animalId: 'the-new-one',
        speciesId: dog,
        day: today,
        at: now,
      );

      final s = await repo.summaryFor(me, today: today);
      expect(
        s.xp,
        Rewards.discoveryXp + Rewards.newSpeciesXp,
        reason: 'the animal being recorded must not count as prior evidence',
      );
    });

    test('recording the same discovery twice pays once', () async {
      // THE property this ledger exists for. A retried sync, a rebuilt widget
      // and a double tap all call this again, and a counter would drift
      // upward with no way back.
      for (var i = 0; i < 5; i++) {
        await repo.recordDiscovery(
          userId: me,
          animalId: 'animal-1',
          speciesId: dog,
          day: today,
          at: now,
        );
      }

      final s = await repo.summaryFor(me, today: today);
      expect(s.xp, Rewards.discoveryXp + Rewards.newSpeciesXp);

      final rows = await db.select(db.rewardLedger).get();
      expect(rows.length, 4, reason: 'XP and seeds, for the find and the bonus');
    });

    test('a repeat does not rewrite when the award was earned', () async {
      // insertOnConflictUpdate would pass the test above and still be wrong:
      // it rewrites earnedAt to the retry's clock, so a sighting made in a
      // park appears to have happened during a background sync days later.
      await repo.recordDiscovery(
        userId: me,
        animalId: 'animal-1',
        speciesId: dog,
        day: today,
        at: now,
      );
      await repo.recordDiscovery(
        userId: me,
        animalId: 'animal-1',
        speciesId: dog,
        day: today,
        at: now.add(const Duration(days: 3)),
      );

      final row = await (db.select(db.rewardLedger)..where(
            (r) =>
                r.currency.equals(Rewards.xp) &
                r.reason.equals(Rewards.reasonDiscovery),
          ))
          .getSingle();
      expect(row.earnedAt, now);
    });

    test('another user\'s ledger does not count toward mine', () async {
      await repo.recordDiscovery(
        userId: me,
        animalId: 'a1',
        speciesId: dog,
        day: today,
        at: now,
      );
      await repo.recordDiscovery(
        userId: 'someone-else',
        animalId: 'a2',
        speciesId: cat,
        day: today,
        at: now,
      );

      final mine = await repo.summaryFor(me, today: today);
      expect(mine.xp, Rewards.discoveryXp + Rewards.newSpeciesXp);
    });
  });

  group('confirmations', () {
    test('a confirmation pays less than a discovery', () async {
      await alreadyHolds(speciesId: dog, animalId: 'my-dog');
      await animalRow(
        id: 'their-dog',
        speciesId: dog,
        createdBy: 'someone-else',
      );

      await repo.recordConfirmation(
        userId: me,
        sightingId: 's1',
        animalId: 'their-dog',
        day: today,
        at: now,
      );

      final s = await repo.summaryFor(me, today: today);
      expect(s.xp, Rewards.confirmationXp);
      expect(Rewards.confirmationXp, lessThan(Rewards.discoveryXp));
    });

    test('confirming a species you have never logged pays the bonus', () async {
      // A new card in your guide is a new card however it got there.
      await animalRow(
        id: 'their-cat',
        speciesId: cat,
        createdBy: 'someone-else',
      );

      await repo.recordConfirmation(
        userId: me,
        sightingId: 's1',
        animalId: 'their-cat',
        day: today,
        at: now,
      );

      final s = await repo.summaryFor(me, today: today);
      expect(s.xp, Rewards.confirmationXp + Rewards.newSpeciesXp);
    });

    test('a confirmation of an animal this device has not got still pays', () async {
      // The animal row can be absent: a notification deep link, or a pull
      // that has not landed yet. The confirmation XP must not be lost because
      // the species could not be looked up.
      await repo.recordConfirmation(
        userId: me,
        sightingId: 's1',
        animalId: 'unknown-animal',
        day: today,
        at: now,
      );

      final s = await repo.summaryFor(me, today: today);
      expect(s.xp, Rewards.confirmationXp);
      expect(s.activeToday, isTrue);
    });

    test('a discovery and a confirmation on the same ref do not collide', () async {
      // The ledger id includes the reason. If it did not, confirming sighting
      // 'x' would be swallowed by a discovery with id 'x'.
      await repo.recordDiscovery(
        userId: me,
        animalId: 'x',
        speciesId: dog,
        day: today,
        at: now,
      );
      await repo.recordConfirmation(
        userId: me,
        sightingId: 'x',
        animalId: 'unknown',
        day: today,
        at: now,
      );

      final s = await repo.summaryFor(me, today: today);
      expect(
        s.xp,
        Rewards.discoveryXp + Rewards.newSpeciesXp + Rewards.confirmationXp,
      );
    });
  });

  group('health notes', () {
    test('a health note pays, but cannot hold a streak on its own', () async {
      // Annotating an old sighting must not mark today active, or the streak
      // becomes a thing you keep without going outside.
      await repo.recordHealthNote(
        userId: me,
        sightingId: 's1',
        day: today,
        at: now,
      );

      final s = await repo.summaryFor(me, today: today);
      expect(s.xp, Rewards.healthNoteXp);
      expect(s.activeToday, isFalse, reason: 'a note is not a day outdoors');
      expect(s.streak, 0);
    });

    test('a zero-value currency writes no row at all', () async {
      await repo.recordHealthNote(
        userId: me,
        sightingId: 's1',
        day: today,
        at: now,
      );
      final seeds = await (db.select(
        db.rewardLedger,
      )..where((r) => r.currency.equals(Rewards.seed))).get();
      expect(seeds, isEmpty, reason: 'health notes pay no seeds');
    });
  });

  group('days and streaks', () {
    test('two finds on one day count as one day, with two finds', () async {
      await repo.recordDiscovery(
        userId: me,
        animalId: 'a1',
        speciesId: dog,
        day: today,
        at: now,
      );
      await repo.recordDiscovery(
        userId: me,
        animalId: 'a2',
        speciesId: dog,
        day: today,
        at: now,
      );

      final days = await db.select(db.dailyActivity).get();
      expect(days.length, 1);
      expect(days.single.finds, 2, reason: 'counts accumulate, not overwrite');

      final s = await repo.summaryFor(me, today: today);
      expect(s.streak, 1, reason: 'one day, however many animals');
    });

    test('finds and confirms are counted separately on the same day', () async {
      await repo.recordDiscovery(
        userId: me,
        animalId: 'a1',
        speciesId: dog,
        day: today,
        at: now,
      );
      await repo.recordConfirmation(
        userId: me,
        sightingId: 's1',
        animalId: 'unknown',
        day: today,
        at: now,
      );

      final row = await db.select(db.dailyActivity).getSingle();
      expect(row.finds, 1);
      expect(row.confirms, 1);
    });

    test('the streak counts consecutive days and best keeps the record', () async {
      for (final offset in [-6, -5, -4, -3, -1, 0]) {
        await repo.recordDiscovery(
          userId: me,
          animalId: 'animal$offset',
          speciesId: dog,
          day: today.plus(offset),
          at: now,
        );
      }

      final s = await repo.summaryFor(me, today: today);
      expect(s.streak, 2, reason: 'yesterday and today; the gap at -2 broke it');
      expect(s.bestStreak, 4, reason: 'the -6..-3 run is the longest');
    });

    test('best streak survives having no current streak', () async {
      for (final offset in [-20, -19, -18]) {
        await repo.recordDiscovery(
          userId: me,
          animalId: 'animal$offset',
          speciesId: dog,
          day: today.plus(offset),
          at: now,
        );
      }

      final s = await repo.summaryFor(me, today: today);
      expect(s.streak, 0);
      expect(s.bestStreak, 3, reason: 'a record you lost is still a record');
    });

    test('recentActive holds only the last seven days', () async {
      for (final offset in [-9, -8, -3, 0]) {
        await repo.recordDiscovery(
          userId: me,
          animalId: 'animal$offset',
          speciesId: dog,
          day: today.plus(offset),
          at: now,
        );
      }

      final s = await repo.summaryFor(me, today: today);
      expect(
        s.recentActive,
        {today.plus(-3).ordinal, today.ordinal},
        reason: 'the -9 and -8 days are outside the seven-day row',
      );
    });

    test('an unreadable day row does not zero the streak', () async {
      await repo.recordDiscovery(
        userId: me,
        animalId: 'a1',
        speciesId: dog,
        day: today,
        at: now,
      );
      await db.into(db.dailyActivity).insert(
        DailyActivityCompanion.insert(
          userId: me,
          day: 'corrupt',
          finds: const Value(1),
        ),
      );

      final s = await repo.summaryFor(me, today: today);
      expect(s.streak, 1, reason: 'one bad row must not cost the whole streak');
    });
  });

  group('the live stream', () {
    test('it emits when a discovery commits', () async {
      final seen = <int>[];
      final sub = repo
          .watchSummary(me, today: today)
          .listen((s) => seen.add(s.xp));
      addTearDown(sub.cancel);

      await pumpEventQueue();
      await repo.recordDiscovery(
        userId: me,
        animalId: 'a1',
        speciesId: dog,
        day: today,
        at: now,
      );
      await pumpEventQueue();

      expect(seen, isNotEmpty, reason: 'the stream must emit at all');
      expect(
        seen.last,
        Rewards.discoveryXp + Rewards.newSpeciesXp,
        reason: 'the last emission must reflect the write',
      );
    });

    test('it reports a streak and an XP total from the same moment', () async {
      // The merged-stream version passed an XP assertion while emitting a
      // summary whose streak came from before the write. Both halves are
      // checked in one emission here, which is the only way to see it.
      final seen = <({int xp, int streak})>[];
      final sub = repo
          .watchSummary(me, today: today)
          .listen((s) => seen.add((xp: s.xp, streak: s.streak)));
      addTearDown(sub.cancel);

      await pumpEventQueue();
      await repo.recordDiscovery(
        userId: me,
        animalId: 'a1',
        speciesId: dog,
        day: today,
        at: now,
      );
      await pumpEventQueue();

      expect(seen.last.xp, Rewards.discoveryXp + Rewards.newSpeciesXp);
      expect(seen.last.streak, 1);
    });
  });
}
