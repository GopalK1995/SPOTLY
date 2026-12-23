import 'package:drift/drift.dart';

import '../../shared/calendar_day.dart';
import '../../shared/models/progress_summary.dart';
import '../../shared/progress.dart';
import '../../shared/repositories/progress_repository.dart';
import '../../shared/rewards.dart';
import 'app_database.dart';

/// [ProgressRepository] over the local ledger.
///
/// Nothing here reaches the network. XP is a local fact first and a synced
/// one second: a discovery made in a park with no signal has to pay out
/// immediately, and the ledger's deterministic ids are what let the same row
/// arrive from the server later without paying twice.
class DriftProgressRepository implements ProgressRepository {
  final AppDatabase _db;

  DriftProgressRepository(this._db);

  @override
  Future<ProgressSummary> summaryFor(
    String userId, {
    required CalendarDay today,
  }) async {
    final totals = await _totals(userId);
    final days = await _activeDays(userId);
    return _summarise(totals, days, today);
  }

  @override
  Stream<ProgressSummary> watchSummary(
    String userId, {
    required CalendarDay today,
  }) {
    // One watched query over BOTH tables, rather than two streams merged.
    //
    // Merging was the first attempt and it is wrong in a way that is hard to
    // see: each branch recomputes its own half and reads the other, so two
    // emissions can carry an XP total and a streak sampled a moment apart.
    // That is precisely the disagreement ProgressSummary exists to prevent --
    // a bar rendering past its own label. Here every emission recomputes the
    // whole summary from one point in time.
    //
    // The SELECT itself is a placeholder; `readsFrom` is the real content,
    // and it is what makes Drift re-run this when either table commits.
    return _db
        .customSelect(
          'SELECT 1',
          readsFrom: {_db.rewardLedger, _db.dailyActivity},
        )
        .watch()
        .asyncMap((_) => summaryFor(userId, today: today));
  }

  ProgressSummary _summarise(
    ({int xp, int seeds}) totals,
    List<CalendarDay> days,
    CalendarDay today,
  ) {
    final window = today.ordinal - 6;
    return ProgressSummary(
      xp: totals.xp,
      seeds: totals.seeds,
      streak: Progress.streak(days, today: today),
      bestStreak: _longestRun(days),
      activeToday: days.any((d) => d.ordinal == today.ordinal),
      recentActive: days
          .map((d) => d.ordinal)
          .where((o) => o >= window && o <= today.ordinal)
          .toSet(),
    );
  }

  Future<({int xp, int seeds})> _totals(String userId) async {
    final rows = await (_db.select(
      _db.rewardLedger,
    )..where((r) => r.userId.equals(userId))).get();
    return _sum(rows);
  }

  ({int xp, int seeds}) _sum(List<RewardLedgerData> rows) {
    var xp = 0;
    var seeds = 0;
    for (final r in rows) {
      if (r.currency == Rewards.xp) {
        xp += r.amount;
      } else if (r.currency == Rewards.seed) {
        seeds += r.amount;
      }
    }
    return (xp: xp, seeds: seeds);
  }

  Future<List<CalendarDay>> _activeDays(String userId) async {
    final rows = await (_db.select(
      _db.dailyActivity,
    )..where((a) => a.userId.equals(userId))).get();
    // An unparseable day is skipped rather than fatal: one bad row must not
    // take the streak to zero for every other day.
    return rows.map((r) => CalendarDay.tryParse(r.day)).nonNulls.toList();
  }

  /// The longest unbroken run anywhere in the history.
  ///
  /// Distinct from the current streak, which only counts the run touching
  /// today. "Best 19" next to "12 day streak" is two different questions.
  static int _longestRun(List<CalendarDay> days) {
    if (days.isEmpty) return 0;
    final sorted = days.map((d) => d.ordinal).toSet().toList()..sort();
    var best = 1;
    var run = 1;
    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i] == sorted[i - 1] + 1) {
        run++;
        if (run > best) best = run;
      } else {
        run = 1;
      }
    }
    return best;
  }

  @override
  Future<void> recordDiscovery({
    required String userId,
    required String animalId,
    required String speciesId,
    required CalendarDay day,
    required DateTime at,
  }) => _db.transaction(() async {
    final first = await _isFirstOfSpecies(
      userId: userId,
      speciesId: speciesId,
      excludingAnimalId: animalId,
    );

    await _award(
      userId: userId,
      reason: Rewards.reasonDiscovery,
      refId: animalId,
      xp: Rewards.discoveryXp,
      seeds: Rewards.discoverySeeds,
      at: at,
    );
    if (first) {
      await _award(
        userId: userId,
        reason: Rewards.reasonNewSpecies,
        // Keyed by SPECIES, not by the animal. A species can only be new
        // once, and keying this by animal would pay the bonus again the next
        // time the user logged the same species from a different animal.
        refId: speciesId,
        xp: Rewards.newSpeciesXp,
        seeds: Rewards.newSpeciesSeeds,
        at: at,
      );
    }
    await _markDay(userId, day, finds: 1);
  });

  @override
  Future<void> recordConfirmation({
    required String userId,
    required String sightingId,
    required String animalId,
    required CalendarDay day,
    required DateTime at,
  }) => _db.transaction(() async {
    await _award(
      userId: userId,
      reason: Rewards.reasonConfirmation,
      refId: sightingId,
      xp: Rewards.confirmationXp,
      seeds: Rewards.confirmationSeeds,
      at: at,
    );

    final animal = await (_db.select(
      _db.animals,
    )..where((a) => a.id.equals(animalId))).getSingleOrNull();

    if (animal != null) {
      final first = await _isFirstOfSpecies(
        userId: userId,
        speciesId: animal.speciesId,
        // The animal being confirmed is somebody ELSE'S, so it is not among
        // this user's own animals and nothing needs excluding. Passing it
        // anyway costs nothing and means a self-confirmation -- which the
        // app does not offer today -- would not silently count itself.
        excludingAnimalId: animalId,
      );
      if (first) {
        await _award(
          userId: userId,
          reason: Rewards.reasonNewSpecies,
          refId: animal.speciesId,
          xp: Rewards.newSpeciesXp,
          seeds: Rewards.newSpeciesSeeds,
          at: at,
        );
      }
    }

    await _markDay(userId, day, confirms: 1);
  });

  /// Whether [speciesId] is absent from everything else this user has logged.
  ///
  /// "Logged" means discovered OR confirmed, which is why this goes through
  /// sightings rather than just `animals.createdBy`: a species you first met
  /// by confirming somebody else's animal is in your guide, and must not pay
  /// the new-species bonus a second time when you later discover your own.
  Future<bool> _isFirstOfSpecies({
    required String userId,
    required String speciesId,
    required String excludingAnimalId,
  }) async {
    final mine = _db.selectOnly(_db.sightings)
      ..addColumns([_db.sightings.animalId])
      ..where(
        _db.sightings.userId.equals(userId) &
            _db.sightings.animalId.equals(excludingAnimalId).not(),
      );

    final animalIds = (await mine.get())
        .map((r) => r.read(_db.sightings.animalId))
        .nonNulls
        .toSet();

    if (animalIds.isEmpty) return true;

    final held = await (_db.select(_db.animals)..where(
          (a) => a.id.isIn(animalIds) & a.speciesId.equals(speciesId),
        ))
        .get();

    return held.isEmpty;
  }

  @override
  Future<void> recordHealthNote({
    required String userId,
    required String sightingId,
    required CalendarDay day,
    required DateTime at,
  }) => _db.transaction(() async {
    await _award(
      userId: userId,
      reason: Rewards.reasonHealthNote,
      refId: sightingId,
      xp: Rewards.healthNoteXp,
      seeds: Rewards.healthNoteSeeds,
      at: at,
    );
    // Deliberately does NOT mark the day active. A health note is attached to
    // a sighting, and that sighting already marked it; counting it again
    // would let somebody hold a streak by annotating old rows.
  });

  /// Writes one award per non-zero currency, ignoring a repeat.
  Future<void> _award({
    required String userId,
    required String reason,
    required String refId,
    required int xp,
    required int seeds,
    required DateTime at,
  }) async {
    for (final (currency, amount) in [(Rewards.xp, xp), (Rewards.seed, seeds)]) {
      if (amount <= 0) continue;
      await _db
          .into(_db.rewardLedger)
          .insert(
            RewardLedgerCompanion.insert(
              id: Rewards.ledgerId(
                currency: currency,
                reason: reason,
                refId: refId,
              ),
              userId: userId,
              currency: currency,
              amount: amount,
              reason: reason,
              refId: Value(refId),
              earnedAt: at,
            ),
            // The idempotency, in one word. NOT `insertOnConflictUpdate`:
            // an update would rewrite `earnedAt` to the retry's clock, and a
            // sighting would appear to have been made at the moment of a
            // background sync days later.
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  /// Marks [day] active, adding to whatever is already counted there.
  ///
  /// Read-then-write inside the caller's transaction rather than an upsert,
  /// because the counts accumulate and `insertOnConflictUpdate` would replace
  /// them with 1.
  Future<void> _markDay(
    String userId,
    CalendarDay day, {
    int finds = 0,
    int confirms = 0,
  }) async {
    final key = day.iso;
    final existing =
        await (_db.select(_db.dailyActivity)..where(
              (a) => a.userId.equals(userId) & a.day.equals(key),
            ))
            .getSingleOrNull();

    if (existing == null) {
      await _db
          .into(_db.dailyActivity)
          .insert(
            DailyActivityCompanion.insert(
              userId: userId,
              day: key,
              finds: Value(finds),
              confirms: Value(confirms),
            ),
          );
      return;
    }

    await (_db.update(_db.dailyActivity)..where(
          (a) => a.userId.equals(userId) & a.day.equals(key),
        ))
        .write(
          DailyActivityCompanion(
            finds: Value(existing.finds + finds),
            confirms: Value(existing.confirms + confirms),
          ),
        );
  }
}
