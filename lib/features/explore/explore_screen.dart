import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/maps/spotly_map_view.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/models/animal.dart';
import '../../shared/models/rarity_tier.dart';
import '../../shared/models/species.dart';
import 'explore_providers.dart';
import 'widgets/animal_marker.dart';
import 'widgets/recentre_button.dart';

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
      // Edge to edge: the map runs under the status bar the way every
      // current map app does. Controls are inset individually rather than
      // wrapping the whole body in a SafeArea, which left a coloured band
      // across the top.
      extendBody: true,
      body: switch ((animalsAsync, speciesAsync, centreAsync)) {
        (
          AsyncData(value: final animals),
          AsyncData(value: final speciesById),
          AsyncData(value: final centre),
        ) =>
          Stack(
            children: [
              SpotlyMapView(
                centre: centre,
                animals: animals,
                tileProvider: tileProvider,
                markerBuilder: (animal) => AnimalMarker(
                  animal: animal,
                  tier:
                      speciesById[animal.speciesId]?.rarity ??
                      RarityTier.common,
                  onTap: () => _showAnimalSheet(
                    context,
                    animal,
                    speciesById[animal.speciesId],
                  ),
                ),
              ),
              // Only offered when the device gave us a real fix. Comparing
              // the centre against `defaultCentre` would look equivalent and
              // be wrong: someone standing in central Bangalore compares
              // equal to the fallback and would lose the control.
              if (ref.watch(currentPositionProvider).value != null)
                Positioned(
                  right: 16,
                  bottom: 24 + MediaQuery.of(context).padding.bottom,
                  child: RecentreButton(
                    onPressed: () => ref.invalidate(mapCentreProvider),
                  ),
                ),
            ],
          ),
        (AsyncError(), _, _) ||
        (_, AsyncError(), _) ||
        (_, _, AsyncError()) => _ExploreError(
          onRetry: () {
            ref.invalidate(mapCentreProvider);
            ref.invalidate(nearbyAnimalsProvider);
            ref.invalidate(speciesByIdProvider);
          },
        ),
        _ => const _ExploreLoading(),
      },
    );
  }

  void _showAnimalSheet(BuildContext context, Animal animal, Species? species) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) =>
          _AnimalDetailSheet(animal: animal, species: species),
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
                Icon(
                  Icons.visibility_outlined,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text('${animal.sightingCount} sightings'),
                const SizedBox(width: 20),
                Icon(
                  Icons.schedule_outlined,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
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

/// Shown while the first read of location and animals resolves.
///
/// A tinted ground rather than a spinner on bare white, so arriving at the
/// map reads as content filling in rather than a different screen replacing
/// this one.
class _ExploreLoading extends StatelessWidget {
  const _ExploreLoading();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.background,
      child: Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
      ),
    );
  }
}

/// The error state, written for a person standing outside holding a phone.
///
/// It deliberately does not print the exception. "Exception: no database"
/// tells a user nothing they can act on, and naming a failure while offering
/// no way forward is worse than saying nothing.
class _ExploreError extends StatelessWidget {
  final VoidCallback onRetry;
  const _ExploreError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ColoredBox(
      color: AppColors.background,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.map_outlined,
                size: 56,
                color: AppColors.ink.withValues(alpha: 0.25),
              ),
              const SizedBox(height: 16),
              Text(
                'The map is not loading',
                textAlign: TextAlign.center,
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'Check your connection and try again. Your discoveries are '
                'saved on this device either way.',
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(
                  color: AppColors.ink.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ),
        ),
      ),
    );
  }
}
