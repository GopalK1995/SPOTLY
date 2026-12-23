import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/calendar_day.dart';
import '../../../shared/models/animal.dart';
import '../../../shared/models/sighting.dart';
import '../../../shared/utils/approximate_location.dart';
import '../../auth/auth_providers.dart';
import '../../explore/explore_providers.dart';
import '../../progress/progress_providers.dart';
import '../capture_providers.dart';
import '../../../shared/widgets/spotly_button.dart';
import '../../sync/sync_controller.dart';

/// Screen 3 of 3: confirm the approximate location and publish.
class CaptureConfirmScreen extends ConsumerStatefulWidget {
  const CaptureConfirmScreen({super.key});

  @override
  ConsumerState<CaptureConfirmScreen> createState() =>
      _CaptureConfirmScreenState();
}

class _CaptureConfirmScreenState extends ConsumerState<CaptureConfirmScreen> {
  bool _publishing = false;
  String? _error;

  Future<void> _publish() async {
    // Guarded, not merely disabled: a double tap on a slow device lands both
    // taps before the first rebuild, and would otherwise create two animals
    // from one photo.
    if (_publishing) return;
    setState(() {
      _publishing = true;
      _error = null;
    });

    try {
      final draft = ref.read(captureDraftProvider);
      final user = ref.read(authRepositoryProvider).currentUser;
      if (user == null) throw StateError('not signed in');

      final exact =
          await ref.read(locationServiceProvider).current() ?? defaultCentre;

      final now = DateTime.now();
      final animalId = 'a-${now.microsecondsSinceEpoch}';

      // Fuzz once, use for both rows. The exact point is never written.
      final published = approximate(exact, animalId);

      // The *approximate* point, never the exact one: a neighbourhood name
      // derived from an already-fuzzed position cannot become an address
      // (§22). `describe` is contracted never to throw and is internally
      // bounded, so the worst case here is a null after five seconds -- the
      // discovery saves either way.
      final place = await ref
          .read(placeNameServiceProvider)
          .describe(published);

      final photoPath = await ref
          .read(photoStoreProvider)
          .save(draft.photoPath!, animalId);

      await ref
          .read(animalRepositoryProvider)
          .publish(
            animal: Animal(
              id: animalId,
              name: draft.name.trim(),
              speciesId: draft.speciesId!,
              photoUrl: photoPath,
              approxLocation: published,
              sightingCount: 1,
              lastSeenAt: now,
              discoveryPlace: place,
            ),
            sighting: Sighting(
              id: 'sig-${now.microsecondsSinceEpoch}',
              animalId: animalId,
              userId: user.id,
              photoPath: photoPath,
              location: published,
              health: draft.health!,
              note: draft.characteristics.trim().isEmpty
                  ? null
                  : draft.characteristics.trim(),
              observedAt: now,
            ),
          );

      // XP after the animal exists, and deliberately outside the publish:
      // a crash between the two loses points, not the discovery, and the
      // ledger's deterministic ids mean re-awarding later is a no-op.
      await ref
          .read(progressRepositoryProvider)
          .recordDiscovery(
            userId: user.id,
            animalId: animalId,
            speciesId: draft.speciesId!,
            day: CalendarDay.of(now),
            at: now,
          );

      ref.read(captureDraftProvider.notifier).reset();
      // The map reads from the database, so invalidating is what makes the new
      // animal appear without a restart.
      ref.invalidate(nearbyAnimalsProvider);

      // Fire and forget, AFTER the local write has committed. The discovery
      // is already safe on this device; whether it reaches the server in the
      // next second is not something to make the user wait on, and not
      // something for them to solve if it fails.
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());

      if (mounted) context.go('/explore');
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not save this spot. Your photo is still here — try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('Where you found it'),
        backgroundColor: AppColors.bg,
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.location_on_outlined,
              size: 48,
              color: AppColors.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'Published roughly, not exactly',
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Spotly shows this animal about '
              '${approximateOffsetMetres.round()} metres from where you '
              'actually are, so your exact location is never shared.',
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: AppColors.muted),
            ),
            const Spacer(),
            if (_error != null) ...[
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 12),
            ],
            SpotlyButton(
              label: 'Publish',
              loading: _publishing,
              onPressed: _publishing ? null : _publish,
            ),
          ],
        ),
      ),
    );
  }
}
