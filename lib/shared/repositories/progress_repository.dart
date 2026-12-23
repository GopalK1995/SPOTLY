import '../calendar_day.dart';
import '../models/progress_summary.dart';

/// XP, seeds and streaks.
///
/// Every award method is idempotent on its reference id. Callers are allowed
/// to be careless -- a retry, a rebuilt widget, a resynced row -- and the
/// second call must change nothing.
abstract interface class ProgressRepository {
  /// Everything the profile header needs, recomputed from the ledger.
  Future<ProgressSummary> summaryFor(String userId, {required CalendarDay today});

  /// Watches [summaryFor], so a sighting logged on another screen moves the
  /// bar without anybody wiring up a refresh.
  Stream<ProgressSummary> watchSummary(String userId, {required CalendarDay today});

  /// Records that [userId] discovered a new animal.
  ///
  /// Pays the discovery award, adds the new-species bonus when this is the
  /// first of its species for this user, and marks the day active. One call,
  /// one transaction: XP that lands without the day being marked would give
  /// the user points and still break their streak.
  ///
  /// **Whether it is a first is decided here, not by the caller.** The caller
  /// would have to ask before writing the animal, because afterwards the new
  /// animal is itself evidence that the species was already held -- an
  /// ordering dependency that works until somebody moves one line. This
  /// counts the user's OTHER animals of [speciesId] instead, so it gives the
  /// same answer whenever it is called.
  Future<void> recordDiscovery({
    required String userId,
    required String animalId,
    required String speciesId,
    required CalendarDay day,
    required DateTime at,
  });

  /// Records that [userId] confirmed somebody else's animal.
  ///
  /// Confirming an animal of a species you have never logged earns the
  /// new-species bonus too: it is a new card in your guide either way.
  Future<void> recordConfirmation({
    required String userId,
    required String sightingId,
    required String animalId,
    required CalendarDay day,
    required DateTime at,
  });

  /// Records a health observation on a sighting.
  Future<void> recordHealthNote({
    required String userId,
    required String sightingId,
    required CalendarDay day,
    required DateTime at,
  });
}
