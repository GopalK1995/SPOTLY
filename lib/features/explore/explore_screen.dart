import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/maps/spotly_map_view.dart';
import '../../shared/models/animal.dart';
import '../../shared/models/rarity_tier.dart';
import '../../shared/models/species.dart';
import 'explore_providers.dart';
import 'widgets/animal_marker.dart';

/// The Explore tab: a stylised map of nearby animal sightings.
///
/// Watches Riverpod providers for data and owns layout/state; the actual
/// `flutter_map` widget lives in `lib/core/maps/spotly_map_view.dart` so
/// this file never imports a vendor map package (enforced by
/// `test/architecture_test.dart`).
class ExploreScreen extends ConsumerWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final animalsAsync = ref.watch(nearbyAnimalsProvider);
    final speciesAsync = ref.watch(speciesByIdProvider);
    final centreAsync = ref.watch(mapCentreProvider);
    final tileProvider = ref.watch(tileProviderProvider);

    return Scaffold(
      body: SafeArea(
        child: switch ((animalsAsync, speciesAsync, centreAsync)) {
          (AsyncData(value: final animals),
            AsyncData(value: final speciesById),
            AsyncData(value: final centre)) =>
            SpotlyMapView(
              centre: centre,
              animals: animals,
              tileProvider: tileProvider,
              markerBuilder: (animal) => AnimalMarker(
                animal: animal,
                tier: speciesById[animal.speciesId]?.rarity ?? RarityTier.common,
                onTap: () => _showAnimalSheet(context, animal, speciesById[animal.speciesId]),
              ),
            ),
          (AsyncError(:final error), _, _) ||
          (_, AsyncError(:final error), _) ||
          (_, _, AsyncError(:final error)) =>
            Center(child: Text('Could not load the map: $error')),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }

  void _showAnimalSheet(BuildContext context, Animal animal, Species? species) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => _AnimalDetailSheet(animal: animal, species: species),
    );
  }
}

class _AnimalDetailSheet extends StatelessWidget {
  final Animal animal;
  final Species? species;

  const _AnimalDetailSheet({required this.animal, required this.species});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lastSeen = animal.lastSeenAt;
    final lastSeenLabel =
        '${lastSeen.year}-${lastSeen.month.toString().padLeft(2, '0')}-'
        '${lastSeen.day.toString().padLeft(2, '0')}';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(animal.name, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text(
              species?.name ?? 'Unknown species',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.visibility_outlined, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Text('${animal.sightingCount} sightings'),
                const SizedBox(width: 20),
                Icon(Icons.schedule_outlined, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Text('Last seen $lastSeenLabel'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
