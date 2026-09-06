import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/earned_badge.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/repositories/collection_repository.dart';

class FakeCollectionRepository implements CollectionRepository {
  final CollectionSummary result;
  final List<EarnedBadge> badgeResult;

  FakeCollectionRepository({
    CollectionSummary? result,
    List<EarnedBadge>? badges,
  }) : result = result ?? emptySummary(),
       badgeResult = badges ?? const [];

  /// A function rather than a const: the rarity map is built from
  /// `RarityTier.values`, and sharing one instance between tests would let one
  /// test's mutation reach another.
  static CollectionSummary emptySummary() => CollectionSummary(
    shelves: const [],
    speciesCollected: 0,
    speciesTotal: 17,
    rarity: {for (final t in RarityTier.values) t: 0},
    places: const [],
  );

  @override
  Future<CollectionSummary> summary(String userId) async => result;

  @override
  Future<List<EarnedBadge>> badges(String userId) async => badgeResult;
}

/// Fails every call, for exercising the Collection screen's error state.
class ThrowingCollectionRepository implements CollectionRepository {
  @override
  Future<CollectionSummary> summary(String userId) async =>
      throw Exception('no database');

  @override
  Future<List<EarnedBadge>> badges(String userId) async =>
      throw Exception('no database');
}
