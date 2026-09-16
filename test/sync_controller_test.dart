import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/sync/sync_controller.dart';
import 'package:spotly/features/sync/sync_providers.dart';
import 'package:spotly/shared/repositories/sync_service.dart';

import 'package:drift/native.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/sync/sync_backfill.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/spotly_user.dart';

import 'package:spotly/shared/models/geo_point.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_location_service.dart';
import 'fakes/fake_sync_service.dart';

ProviderContainer _container(SyncService sync) {
  // The controller backfills before its first push, which needs a real
  // database and a signed-in user. An in-memory one is enough: these tests
  // are about the controller's own behaviour, and the backfill has its own
  // file.
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  addTearDown(db.close);

  final c = ProviderContainer(
    overrides: [
      syncServiceProvider.overrideWithValue(sync),
      // The controller pulls at the map's centre after pushing, so it needs
      // somewhere to be.
      locationServiceProvider.overrideWithValue(
        FakeLocationService(
          granted: true,
          position: const GeoPoint(lat: 12.9716, lng: 77.5946),
        ),
      ),
      syncBackfillProvider.overrideWithValue(SyncBackfill(db)),
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(
          initialUser: SpotlyUser(
            id: 'a1b2c3d4-0000-4000-8000-000000000001',
            displayName: 'Krishna',
            createdAt: DateTime(2026, 9, 1),
          ),
        ),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('a successful sync settles', () async {
    final sync = FakeSyncService(outcome: const SyncOutcome(pushed: 3));
    final c = _container(sync);

    await c.read(syncControllerProvider.notifier).syncNow();
    final state = c.read(syncControllerProvider);

    expect(sync.pushes, 1);
    expect(state.phase, SyncPhase.idle);
    expect(state.pending, 0);
    expect(state.settled, isTrue);
    expect(state.lastSuccess, isNotNull);
  });

  test('being offline is not a failure', () async {
    // The distinction the UI hangs on. "12 discoveries failed to sync" is
    // alarming and, on a train, wrong.
    final sync = FakeSyncService(
      outcome: const SyncOutcome(pending: 12, offline: true),
    );
    final c = _container(sync);

    await c.read(syncControllerProvider.notifier).syncNow();

    expect(c.read(syncControllerProvider).phase, SyncPhase.offline);
    expect(c.read(syncControllerProvider).pending, 12);
  });

  test('rows left behind with a live connection is a failure', () async {
    final sync = FakeSyncService(outcome: const SyncOutcome(pending: 2));
    final c = _container(sync);

    await c.read(syncControllerProvider.notifier).syncNow();

    expect(c.read(syncControllerProvider).phase, SyncPhase.failed);
  });

  test('two syncs at once run once', () async {
    // Triggered from app start, after a publish, after a confirmation and by
    // hand. Two drains over one queue would send the same rows twice.
    final sync = FakeSyncService(outcome: const SyncOutcome(pushed: 1));
    final c = _container(sync);
    final controller = c.read(syncControllerProvider.notifier);

    await Future.wait([
      controller.syncNow(),
      controller.syncNow(),
      controller.syncNow(),
    ]);

    expect(sync.pushes, 1);
  });

  test('a later sync runs again once the first has finished', () async {
    // The guard must not latch: it deduplicates concurrent calls, it does not
    // make sync a once-per-launch event.
    final sync = FakeSyncService(outcome: const SyncOutcome(pushed: 1));
    final c = _container(sync);
    final controller = c.read(syncControllerProvider.notifier);

    await controller.syncNow();
    await controller.syncNow();

    expect(sync.pushes, 2);
  });

  test('a service that breaks its no-throw contract does not hang the UI', () {
    // SyncService promises not to throw. If it ever does, the screen must not
    // be left saying 'running' forever.
    return Future(() async {
      final c = _container(_ThrowingSync());
      await c.read(syncControllerProvider.notifier).syncNow();

      expect(c.read(syncControllerProvider).phase, SyncPhase.failed);
    });
  });

  test(
    'the pending count is read at startup, not assumed to be zero',
    () async {
      // The queue survives restarts. A launch that assumed zero would show
      // 'everything synced' over a queue of unsent discoveries.
      final sync = FakeSyncService(pending: 7);
      final c = _container(sync);

      c.read(syncControllerProvider);
      await c.read(syncControllerProvider.notifier).refreshPending();

      expect(c.read(syncControllerProvider).pending, 7);
      expect(c.read(syncControllerProvider).settled, isFalse);
    },
  );

  test('it claims nothing until it has actually read the queue', () async {
    // The one wrong answer that matters. Defaulting to idle renders
    // "Backed up -- everything on this phone is saved" on a launch that could
    // not read its own outbox: telling someone their discoveries are safe at
    // the exact moment nothing is known about whether they are.
    final c = _container(_ThrowingSync());

    final initial = c.read(syncControllerProvider);
    expect(initial.phase, SyncPhase.unknown);
    expect(initial.settled, isFalse);

    await c.read(syncControllerProvider.notifier).refreshPending();

    expect(
      c.read(syncControllerProvider).phase,
      SyncPhase.unknown,
      reason: 'a failed read must not be promoted to a promise',
    );
  });

  test('reading the queue successfully is what makes it settled', () async {
    final c = _container(FakeSyncService(pending: 0));

    expect(c.read(syncControllerProvider).settled, isFalse, reason: 'unknown');

    await c.read(syncControllerProvider.notifier).refreshPending();

    expect(c.read(syncControllerProvider).phase, SyncPhase.idle);
    expect(c.read(syncControllerProvider).settled, isTrue);
  });

  test('it pulls after pushing, at the map centre', () async {
    final sync = FakeSyncService(outcome: const SyncOutcome(pushed: 1));
    final c = _container(sync);

    await c.read(syncControllerProvider.notifier).syncNow();

    expect(sync.pushes, 1);
    expect(sync.pulls, 1, reason: 'a push with no pull leaves the map stale');
  });

  test('being offline skips the pull rather than failing twice', () async {
    // On a thin connection the push is the one that matters: the user's own
    // work reaching the server beats other people's arriving.
    final sync = FakeSyncService(
      outcome: const SyncOutcome(pending: 3, offline: true),
    );
    final c = _container(sync);

    await c.read(syncControllerProvider.notifier).syncNow();

    expect(sync.pushes, 1);
    expect(sync.pulls, 0);
    expect(c.read(syncControllerProvider).phase, SyncPhase.offline);
  });
}

class _ThrowingSync implements SyncService {
  @override
  Future<int> pendingCount() async => throw StateError('boom');

  @override
  Future<SyncOutcome> push() async => throw StateError('boom');

  @override
  Future<SyncOutcome> pull({
    required double lat,
    required double lng,
    required double radiusMetres,
  }) async => throw StateError('boom');
}
