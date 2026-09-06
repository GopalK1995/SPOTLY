import '../models/collection_summary.dart';

abstract interface class CollectionRepository {
  /// Everything the Collection screen shows, for one user.
  ///
  /// Scoped by user id rather than reading an ambient "current user", so the
  /// repository stays testable and Phase 6 can show a friend's collection
  /// without a second method.
  Future<CollectionSummary> summary(String userId);
}
