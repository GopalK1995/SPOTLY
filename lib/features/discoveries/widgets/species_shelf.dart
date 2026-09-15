import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/animal.dart';
import '../../../shared/models/collection_summary.dart';
import '../../../shared/models/species.dart';
import '../../../shared/widgets/animal_photo.dart';

/// One shelf of the field guide, dealt as a deck.
///
/// Replaces a row of 68px circles. A circular crop reads as a contact list —
/// the same tell the animal card had before Phase 9 — and a row of them gave
/// no sense that a shelf with twenty animals is worth more than one with two.
/// Overlapping cards do: a thick deck looks thick before you read a number.
///
/// Horizontally scrolling rather than a wrapped grid, so one full shelf does
/// not push every other shelf off the screen (§18: a guide has sections you
/// skim).
class SpeciesShelf extends StatelessWidget {
  final Shelf shelf;

  /// Species by id, for the tier colour. Resolved by the screen once rather
  /// than by every card.
  final Map<String, Species> species;

  const SpeciesShelf({super.key, required this.shelf, required this.species});

  /// How far apart consecutive cards sit.
  ///
  /// Less than [cardWidth], which is what makes them overlap, and wide enough
  /// that the spine plus a readable slice of photo survives underneath.
  /// Names the box the deck is laid out in, so a test can assert its width.
  ///
  /// The width is `(n - 1) * step + cardWidth`, and getting it wrong clips the
  /// last card's right edge — a failure that is invisible to a test measuring
  /// card POSITIONS, because the card is still laid out at full size and only
  /// its paint is cut off. Mutation testing found exactly that hole.
  static const contentKey = Key('species-deck-content');

  static const step = 74.0;
  static const cardWidth = 104.0;
  static const cardHeight = 142.0;

  @override
  Widget build(BuildContext context) {
    final animals = shelf.animals;

    return Container(
      width: double.infinity,
      color: AppColors.surface,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                _CategoryChip(label: shelf.name),
                const SizedBox(width: 10),
                Text(
                  animals.length == 1
                      ? '1 animal'
                      : '${animals.length} animals',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: cardHeight,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SizedBox(
                key: contentKey,
                // Every card but the last contributes only its visible step;
                // the last one is full width.
                width: (animals.length - 1) * step + cardWidth,
                child: Stack(
                  children: [
                    for (var i = 0; i < animals.length; i++)
                      Positioned(
                        left: i * step,
                        child: _DeckCard(
                          animal: animals[i],
                          species: species[animals[i].speciesId],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  const _CategoryChip({required this.label});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.bg,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: AppColors.border),
    ),
    child: Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: AppColors.text,
      ),
    ),
  );
}

/// One card in the deck.
///
/// Later siblings in the [Stack] paint last, so each card overlaps the one
/// before it — and the card whose photo is fully visible is also the one that
/// receives a tap in the overlap, so what the eye picks and what the finger
/// hits are the same card.
class _DeckCard extends StatelessWidget {
  final Animal animal;
  final Species? species;

  const _DeckCard({required this.animal, required this.species});

  @override
  Widget build(BuildContext context) {
    final tier = species?.rarity;
    final colour = tier == null ? AppColors.primary : AppColors.rarity(tier);

    return GestureDetector(
      // The same route Phase 4 built. It was made standalone rather than a
      // taller bottom sheet for exactly this: the deck reuses it unchanged.
      onTap: () => GoRouter.of(context).push('/animal/${animal.id}'),
      child: Container(
        width: SpeciesShelf.cardWidth,
        height: SpeciesShelf.cardHeight,
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(14),
          // The card underneath has to stop somewhere visible, or a deck of
          // photos reads as one smeared photograph.
          border: Border.all(color: AppColors.border, width: 2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Row(
            children: [
              // The spine: the strip that stays visible when the next card
              // covers the rest, so tier is legible all the way down a deck
              // rather than only on the top card.
              Container(width: 5, height: double.infinity, color: colour),
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: AnimalPhoto(
                        path: animal.photoUrl,
                        fit: BoxFit.cover,
                        // Mock photo assets are still not on disk, so the
                        // fallback carries the design rather than crashing.
                        fallback: () => ColoredBox(
                          color: colour.withValues(alpha: 0.18),
                          child: Icon(Icons.pets, color: colour, size: 30),
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      color: AppColors.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 7,
                      ),
                      child: Text(
                        animal.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
