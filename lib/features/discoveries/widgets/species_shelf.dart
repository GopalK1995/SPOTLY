import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/animal.dart';
import '../../../shared/models/collection_summary.dart';
import '../../../shared/models/species.dart';
import '../../../shared/widgets/animal_photo.dart';

/// One shelf of the field guide: a heading, a count, and the cards on it.
///
/// Horizontally scrolling rather than a wrapped grid, so a shelf with twenty
/// animals does not push every other shelf off the screen. §18 asks for a
/// field guide, and a guide has sections you skim.
class SpeciesShelf extends StatelessWidget {
  final Shelf shelf;

  /// Species by id, for the rarity ring. Resolved by the screen once rather
  /// than by every card.
  final Map<String, Species> species;

  const SpeciesShelf({super.key, required this.shelf, required this.species});

  @override
  Widget build(BuildContext context) {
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
                Text(
                  shelf.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    letterSpacing: 0.2,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${shelf.animals.length}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink.withValues(alpha: 0.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 108,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: shelf.animals.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, i) => _Card(
                animal: shelf.animals[i],
                species: species[shelf.animals[i].speciesId],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Animal animal;
  final Species? species;

  const _Card({required this.animal, required this.species});

  @override
  Widget build(BuildContext context) {
    final tier = species?.rarity;
    final color = tier == null ? AppColors.primary : AppColors.rarity(tier);

    return GestureDetector(
      // The same route Phase 4 built. It was made standalone rather than a
      // taller bottom sheet for exactly this: the grid reuses it unchanged.
      onTap: () => GoRouter.of(context).push('/animal/${animal.id}'),
      child: SizedBox(
        width: 76,
        child: Column(
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 3),
              ),
              child: ClipOval(
                // Mock photo assets are still not on disk, so the fallback
                // carries the design rather than crashing the shelf.
                child: AnimalPhoto(
                  path: animal.photoUrl,
                  fit: BoxFit.cover,
                  fallback: () => ColoredBox(
                    color: color.withValues(alpha: 0.18),
                    child: Icon(Icons.pets, color: color, size: 28),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              animal.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
