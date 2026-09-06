import 'animal.dart';
import 'rarity_tier.dart';

/// One shelf of the field guide — "Dogs", "Birds".
class Shelf {
  final String name;
  final List<Animal> animals;

  const Shelf({required this.name, required this.animals});
}

/// Everything the Collection screen shows, in one object.
///
/// The shape Phase 4 proved with `AnimalProfile`: one repository call, so the
/// screen cannot render half-loaded and every number is read from the same
/// instant.
///
/// Every figure here is **derived**. Phase 4 spent six tasks removing a stored
/// count that had drifted from the rows it claimed to describe; this phase
/// does not introduce a replacement.
class CollectionSummary {
  final List<Shelf> shelves;

  /// Distinct species discovered, and how many exist in total — "4 of 17".
  /// The denominator is the whole catalogue, not what you have found.
  final int speciesCollected;
  final int speciesTotal;

  /// Every [RarityTier] present, including zeroes, so the breakdown renders a
  /// full row without deciding what a missing key means.
  final Map<RarityTier, int> rarity;

  /// Distinct place names, already de-duplicated. Animals captured with no
  /// connectivity have no place and are absent here.
  final List<String> places;

  const CollectionSummary({
    required this.shelves,
    required this.speciesCollected,
    required this.speciesTotal,
    required this.rarity,
    required this.places,
  });

  int get discovered =>
      shelves.fold(0, (sum, shelf) => sum + shelf.animals.length);

  int get areasExplored => places.length;

  bool get isEmpty => discovered == 0;
}
