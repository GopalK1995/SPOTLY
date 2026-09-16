import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/sync/sync_backfill.dart';
import '../../shared/repositories/sync_service.dart';

/// Overridden in `main()`, like every other infrastructure provider.
final syncServiceProvider = Provider<SyncService>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

/// How many local rows have not reached the server.
///
/// A `FutureProvider` rather than a stream: the number changes when something
/// is written or synced, both of which already invalidate it, and a stream
/// would mean a query on every frame of a screen that shows a small badge.
final pendingSyncCountProvider = FutureProvider<int>(
  (ref) => ref.watch(syncServiceProvider).pendingCount(),
);

/// Queues everything written before Phase 8 existed. Overridden in `main()`
/// because it needs the database directly rather than a repository interface:
/// it walks raw rows, and no repository exposes "everything I own".
final syncBackfillProvider = Provider<SyncBackfill>(
  (ref) => throw UnimplementedError('overridden in main()'),
);
