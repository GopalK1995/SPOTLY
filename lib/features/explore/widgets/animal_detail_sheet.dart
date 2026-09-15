import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/animal.dart';
import '../../../shared/models/rarity_tier.dart';
import '../../../shared/models/species.dart';
import '../../../shared/widgets/animal_photo.dart';

/// Opens [AnimalDetailSheet] as a draggable modal.
///
/// Draggable rather than the previous fixed-height sheet so it can grow when
/// Phase 4 adds a sightings timeline, without this call site changing.
Future<void> showAnimalDetailSheet(
  BuildContext context,
  Animal animal,
  Species? species,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => DraggableScrollableSheet(
      initialChildSize: 0.42,
      minChildSize: 0.28,
      maxChildSize: 0.85,
      expand: false,
      builder: (context, controller) => AnimalDetailSheet(
        animal: animal,
        species: species,
        scrollController: controller,
      ),
    ),
  );
}

/// What one animal looks like up close: photo ringed in its rarity colour,
/// name, species, rarity tier, and how often it has been seen.
///
/// The previous sheet showed no photo and — more importantly — no rarity,
/// on the screen whose whole job is to make a discovery feel like one.
class AnimalDetailSheet extends StatelessWidget {
  final Animal animal;
  final Species? species;
  final ScrollController? scrollController;

  const AnimalDetailSheet({
    super.key,
    required this.animal,
    required this.species,
    this.scrollController,
  });

  static const _tierNames = {
    RarityTier.common: 'Common',
    RarityTier.uncommon: 'Uncommon',
    RarityTier.rare: 'Rare',
    RarityTier.epic: 'Epic',
    RarityTier.legendary: 'Legendary',
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tier = species?.rarity;
    final tierColor = tier == null ? AppColors.primary : AppColors.rarity(tier);
    final seen = animal.lastSeenAt;
    final lastSeen =
        '${seen.day.toString().padLeft(2, '0')}/'
        '${seen.month.toString().padLeft(2, '0')}/${seen.year}';

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: ListView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.ink.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Mock photo assets are not on disk yet (a Phase 0 gap), so
              // errorBuilder carries the design instead of crashing the sheet.
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: tierColor, width: 3),
                ),
                child: ClipOval(
                  child: AnimalPhoto(
                    path: animal.photoUrl,
                    fit: BoxFit.cover,
                    fallback: () => ColoredBox(
                      color: tierColor.withValues(alpha: 0.2),
                      child: Icon(Icons.pets, color: tierColor, size: 32),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      animal.name,
                      style: text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      species?.name ?? 'Species unknown',
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.ink.withValues(alpha: 0.6),
                      ),
                    ),
                    if (tier != null) ...[
                      const SizedBox(height: 8),
                      _RarityChip(tier: tier),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  icon: Icons.visibility_outlined,
                  value: '${animal.sightingCount}',
                  label: animal.sightingCount == 1 ? 'sighting' : 'sightings',
                ),
              ),
              Expanded(
                child: _Stat(
                  icon: Icons.schedule_outlined,
                  value: lastSeen,
                  label: 'Last seen',
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Filled, not tonal. `FilledButton.tonal` draws `secondaryContainer`,
          // which on a dark scheme resolves to a muted green barely separable
          // from the sheet behind it -- the screen's only call to action, and
          // on the emulator it read as a disabled control.
          FilledButton(
            onPressed: () {
              // Pop the sheet first: leaving it on the stack means returning
              // from the card lands on a sheet showing stale counts.
              Navigator.of(context).pop();
              GoRouter.of(context).push('/animal/${animal.id}');
            },
            child: const Text('View profile'),
          ),
        ],
      ),
    );
  }
}

class _RarityChip extends StatelessWidget {
  final RarityTier tier;
  const _RarityChip({required this.tier});

  @override
  Widget build(BuildContext context) {
    final color = AppColors.rarity(tier);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          // 9, not 999: the style lock allows 9/12/14/22 and nothing fully
          // round. A pill here was one of four items on the avoid list.
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          AnimalDetailSheet._tierNames[tier]!,
          style: TextStyle(
            color: AppColors.rarityOnDark(tier),
            fontWeight: FontWeight.w700,
            fontSize: 12,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _Stat({required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 17,
            // Tabular figures so counts and dates do not jitter as they
            // change width.
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            color: AppColors.ink.withValues(alpha: 0.55),
          ),
        ),
      ],
    );
  }
}
