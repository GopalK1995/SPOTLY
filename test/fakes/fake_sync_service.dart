import 'package:spotly/shared/repositories/sync_service.dart';

/// Records what the app asked sync to do.
class FakeSyncService implements SyncService {
  int pushes = 0;
  int pulls = 0;

  /// What the next call answers with.
  SyncOutcome outcome;

  /// Rows waiting. The Profile badge reads this.
  int pending;

  FakeSyncService({this.outcome = const SyncOutcome(), this.pending = 0});

  @override
  Future<int> pendingCount() async => pending;

  @override
  Future<SyncOutcome> push() async {
    pushes++;
    return outcome;
  }

  @override
  Future<SyncOutcome> pull({
    required double lat,
    required double lng,
    required double radiusMetres,
  }) async {
    pulls++;
    return outcome;
  }
}
