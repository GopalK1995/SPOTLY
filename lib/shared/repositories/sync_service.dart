/// What one sync run did, in terms a screen can say out loud.
class SyncOutcome {
  /// Rows that reached the server.
  final int pushed;

  /// Rows that came back from it.
  final int pulled;

  /// Rows still waiting, for whatever reason.
  final int pending;

  /// True when the run stopped because there is no network.
  ///
  /// Kept separate from a failure count so the UI can say "offline" rather
  /// than "12 discoveries failed", which is alarming and, on a train, wrong.
  final bool offline;

  const SyncOutcome({
    this.pushed = 0,
    this.pulled = 0,
    this.pending = 0,
    this.offline = false,
  });

  bool get idle => pushed == 0 && pulled == 0;
}

/// Moves local work to the server and other people's work back.
abstract interface class SyncService {
  /// Drains the outbox.
  ///
  /// **Never throws.** Sync failing is never the user's problem to solve in
  /// the middle of an action, and the queue is durable — the same contract
  /// Phase 5's place lookup and Phase 6's share render carry.
  Future<SyncOutcome> push();

  /// Fetches animals near [lat]/[lng] and the sightings on them.
  ///
  /// **Never deletes local rows.** A pull that returns nothing is a network
  /// fault far more often than it is a deletion, and the app's only copy of a
  /// discovery may be the one it is looking at.
  Future<SyncOutcome> pull({
    required double lat,
    required double lng,
    required double radiusMetres,
  });

  /// How many rows are waiting. Zero means everything on this device has
  /// reached the server.
  Future<int> pendingCount();
}
