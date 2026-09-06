import '../models/collection_summary.dart';
import '../models/earned_badge.dart';

abstract interface class CollectionRepository {
  /// Everything the Collection screen shows, for one user.
  ///
  /// Scoped by user id rather than reading an ambient "current user", so the
  /// repository stays testable and Phase 6 can show a friend's collection
  /// without a second method.
  Future<CollectionSummary> summary(String userId);

  /// All seven §20 badges, with progress, for one user.
  ///
  /// Earned state is recomputed from the user's data every call. The only
  /// thing persisted is the moment a badge first unlocked.
  Future<List<EarnedBadge>> badges(String userId);
}
