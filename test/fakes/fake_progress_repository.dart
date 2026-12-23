import 'package:spotly/shared/calendar_day.dart';
import 'package:spotly/shared/models/progress_summary.dart';
import 'package:spotly/shared/repositories/progress_repository.dart';

/// A [ProgressRepository] that remembers what it was asked to record.
///
/// The real one is covered by `progress_repository_test.dart` against an
/// in-memory database. This exists so widget tests can render a profile at a
/// chosen level without building a ledger, and so the capture and confirm
/// flows can assert that they awarded anything at all -- which is the part
/// that silently stops working when somebody reorders a save.
class FakeProgressRepository implements ProgressRepository {
  ProgressSummary summary;

  final discoveries = <({String userId, String animalId, String speciesId})>[];
  final confirmations = <({String userId, String sightingId, String animalId})>[];
  final healthNotes = <({String userId, String sightingId})>[];

  FakeProgressRepository({this.summary = ProgressSummary.empty});

  @override
  Future<ProgressSummary> summaryFor(
    String userId, {
    required CalendarDay today,
  }) async => summary;

  @override
  Stream<ProgressSummary> watchSummary(
    String userId, {
    required CalendarDay today,
  }) => Stream.value(summary);

  @override
  Future<void> recordDiscovery({
    required String userId,
    required String animalId,
    required String speciesId,
    required CalendarDay day,
    required DateTime at,
  }) async {
    discoveries.add((userId: userId, animalId: animalId, speciesId: speciesId));
  }

  @override
  Future<void> recordConfirmation({
    required String userId,
    required String sightingId,
    required String animalId,
    required CalendarDay day,
    required DateTime at,
  }) async {
    confirmations.add((
      userId: userId,
      sightingId: sightingId,
      animalId: animalId,
    ));
  }

  @override
  Future<void> recordHealthNote({
    required String userId,
    required String sightingId,
    required CalendarDay day,
    required DateTime at,
  }) async {
    healthNotes.add((userId: userId, sightingId: sightingId));
  }
}
