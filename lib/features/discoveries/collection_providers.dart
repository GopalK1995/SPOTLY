import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/collection_summary.dart';
import '../../shared/repositories/collection_repository.dart';
import '../auth/auth_providers.dart';

/// Overridden in `main()`. Interface only here — no vendor imports in feature
/// code.
final collectionRepositoryProvider = Provider<CollectionRepository>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

/// The signed-in user's field guide.
///
/// Returns null when nobody is signed in rather than throwing: the router
/// keeps a signed-out user off this tab, and a screen that crashes on a state
/// the router prevents is a worse failure than one that renders nothing.
final collectionSummaryProvider = FutureProvider<CollectionSummary?>((
  ref,
) async {
  final user = ref.watch(authRepositoryProvider).currentUser;
  if (user == null) return null;
  return ref.watch(collectionRepositoryProvider).summary(user.id);
});
