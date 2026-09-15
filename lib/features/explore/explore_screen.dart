import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/maps/spotly_map_view.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/models/rarity_tier.dart';
import 'explore_providers.dart';
import 'widgets/animal_detail_sheet.dart';
import 'widgets/animal_marker.dart';
import 'widgets/recentre_button.dart';
import '../../shared/widgets/spotly_button.dart';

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
                  onTap: () => showAnimalDetailSheet(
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
                  bottom: 96 + MediaQuery.of(context).padding.bottom,
                  child: RecentreButton(
                    onPressed: () => ref.invalidate(mapCentreProvider),
                  ),
                ),
              // Capture is the primary action, so it takes the primary
              // position and recentre moves above it. The Google Maps
              // arrangement, for the same reason.
              Positioned(
                right: 16,
                bottom: 24 + MediaQuery.of(context).padding.bottom,
                child: FloatingActionButton(
                  onPressed: () => context.push('/capture'),
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  tooltip: 'Spot an animal',
                  child: const Icon(Icons.add_a_photo_outlined),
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
      color: AppColors.bg,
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
      color: AppColors.bg,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.map_outlined,
                size: 56,
                color: AppColors.muted.withValues(alpha: 0.6),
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
                style: text.bodyMedium?.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: 20),
              SpotlyButton(
                label: 'Try again',
                onPressed: onRetry,
                expand: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
