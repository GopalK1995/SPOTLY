import 'rarity_tier.dart';

class Species {
  final String id, name, category, icon;
  final RarityTier rarity;

  /// The collection shelf: Dog, Cat, Bird, Insect, Other.
  ///
  /// Null on a database that has migrated but not yet re-seeded — the
  /// collection groups those under "Other" rather than dropping them.
  final String? groupName;

  const Species({
    required this.id,
    required this.name,
    required this.category,
    required this.rarity,
    required this.icon,
    this.groupName,
  });
}
