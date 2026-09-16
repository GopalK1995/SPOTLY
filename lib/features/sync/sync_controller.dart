import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/repositories/sync_service.dart';
import '../auth/auth_providers.dart';
import '../explore/explore_providers.dart';
import 'sync_providers.dart';

/// What the app is doing about sync right now.
enum SyncPhase {
  /// Nothing has been read yet, so nothing can be claimed.
  ///
  /// The starting value on purpose. Defaulting to [idle] means a launch that
  /// cannot read its own queue renders "Backed up — everything on this phone
  /// is saved", which is the one wrong answer that matters: it tells someone
  /// their discoveries are safe at exactly the moment nothing is known about
  /// whether they are.
  unknown,

  idle,
  running,
  offline,
  failed,
}

@immutable
class SyncStatus {
  final SyncPhase phase;

  /// Rows still on the device.
  final int pending;

  final DateTime? lastSuccess;

  const SyncStatus({
    this.phase = SyncPhase.unknown,
    this.pending = 0,
    this.lastSuccess,
  });

  /// True when everything this device has made is known to be on the server.
  ///
  /// [SyncPhase.unknown] is deliberately NOT settled: "we have not checked"
  /// and "there is nothing to send" are different answers.
  bool get settled => pending == 0 && phase == SyncPhase.idle;

  SyncStatus copyWith({
    SyncPhase? phase,
    int? pending,
    DateTime? lastSuccess,
  }) => SyncStatus(
    phase: phase ?? this.phase,
    pending: pending ?? this.pending,
    lastSuccess: lastSuccess ?? this.lastSuccess,
  );
}

/// Runs sync, and refuses to run two at once.
///
/// Sync is triggered from several places — app start, after a publish, after a
/// confirmation, and by hand from Profile. Without a guard, publishing twice
/// quickly would start two drains over one queue, and both would try to send
/// the same rows. The upsert makes that harmless on the server and wasteful on
/// a phone, which is reason enough.
class SyncController extends Notifier<SyncStatus> {
  Future<void>? _inFlight;

  @override
  SyncStatus build() {
    // Refreshed rather than assumed: the queue survives restarts, so the very
    // first thing a launch should know is how much is waiting.
    unawaited(refreshPending());
    return const SyncStatus();
  }

  Future<void> refreshPending() async {
    try {
      final pending = await ref.read(syncServiceProvider).pendingCount();
      if (!ref.mounted) return;
      // Reaching a real number is what moves this off `unknown`. A failure
      // leaves it there rather than quietly promoting a guess to a promise.
      state = SyncStatus(
        phase: state.phase == SyncPhase.unknown ? SyncPhase.idle : state.phase,
        pending: pending,
        lastSuccess: state.lastSuccess,
      );
    } on Object catch (e) {
      debugPrint('Could not count pending sync rows: $e');
    }
  }

  /// Pushes whatever is queued.
  ///
  /// Never throws and never blocks the caller's own work: every call site is
  /// something the user just did successfully, and sync failing afterwards is
  /// not their problem to solve.
  Future<void> syncNow() {
    // Returns the RUNNING future rather than starting a second one, so a
    // caller that awaits gets the real completion either way.
    return _inFlight ??= _run().whenComplete(() => _inFlight = null);
  }

  Future<void> _run() async {
    if (ref.mounted) state = state.copyWith(phase: SyncPhase.running);

    // Before the first push, and once per install: everything written before
    // the outbox existed has to get INTO the outbox, or the queue stays empty
    // and the app reports a collection as backed up that has never left the
    // phone. Found by checking the server and seeing zero rows under a screen
    // saying otherwise.
    final me = ref.read(authRepositoryProvider).currentUser;
    if (me != null) {
      try {
        await ref.read(syncBackfillProvider).run(me.id);
      } on Object catch (e) {
        debugPrint('Backfill failed: $e');
      }
    }

    SyncOutcome outcome;
    try {
      outcome = await ref.read(syncServiceProvider).push();
    } on Object catch (e) {
      // SyncService promises not to throw. This is the belt on top of that:
      // an exception escaping here would leave the UI stuck on 'running'.
      debugPrint('Sync threw despite its contract: $e');
      if (ref.mounted) state = state.copyWith(phase: SyncPhase.failed);
      return;
    }

    // Then pull, at wherever the map is looking.
    //
    // After the push, not before: the user's own work reaching the server
    // matters more than other people's arriving, and on a thin connection
    // only one of the two is going to finish.
    var pulled = 0;
    if (!outcome.offline) {
      pulled = await _pullNearby();
    }

    if (!ref.mounted) return;

    state = SyncStatus(
      phase: outcome.offline
          ? SyncPhase.offline
          : outcome.pending > 0
          ? SyncPhase.failed
          : SyncPhase.idle,
      pending: outcome.pending,
      lastSuccess: outcome.pushed > 0 || pulled > 0
          ? DateTime.now()
          : state.lastSuccess,
    );
  }

  /// Fetches other people's animals around the map's centre.
  ///
  /// Returns how many arrived, and invalidates the map's own query when any
  /// did — a pull that writes rows nothing re-reads is a pull the user never
  /// sees.
  Future<int> _pullNearby() async {
    try {
      final centre = await ref.read(mapCentreProvider.future);
      final outcome = await ref
          .read(syncServiceProvider)
          .pull(
            lat: centre.lat,
            lng: centre.lng,
            // The same radius Explore itself searches, so the app never shows
            // a gap between "what is near me" and "what was fetched".
            radiusMetres: 50000,
          );

      if (outcome.pulled > 0 && ref.mounted) {
        ref.invalidate(nearbyAnimalsProvider);
      }
      return outcome.pulled;
    } on Object catch (e) {
      // A failed pull leaves the map exactly as it was, which is a complete
      // and usable app. It must never turn a successful push into a failure.
      debugPrint('Pull failed: $e');
      return 0;
    }
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncStatus>(
  SyncController.new,
);
