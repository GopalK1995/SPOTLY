import 'package:flutter_riverpod/flutter_riverpod.dart';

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
