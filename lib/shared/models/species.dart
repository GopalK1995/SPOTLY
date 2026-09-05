import 'rarity_tier.dart';

class Species {
  final String id, name, category, icon;
  final RarityTier rarity;
  const Species({
    required this.id,
    required this.name,
    required this.category,
    required this.rarity,
    required this.icon,
  });
}
