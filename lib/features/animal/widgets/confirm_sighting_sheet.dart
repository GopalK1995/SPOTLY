import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/calendar_day.dart';
import '../../progress/progress_providers.dart';
import '../../../shared/models/geo_point.dart';
import '../../../shared/models/health_observation.dart';
import '../../../shared/models/sighting.dart';
import '../../../shared/utils/approximate_location.dart';
import '../../auth/auth_providers.dart';
import '../../explore/explore_providers.dart';
import '../animal_providers.dart';
import '../../../shared/widgets/spotly_button.dart';
import '../../sync/sync_controller.dart';

/// §13's confirmation: "I found this animal" → "Is this Bruno?".
///
/// Two steps rather than one button, because a misidentification writes a
/// sighting against the wrong animal and nothing later catches it. "No" is a
/// real answer, and it leads to capture.
Future<void> showConfirmSightingSheet(
  BuildContext context,
  String animalId,
  String animalName,
  GeoPoint animalLocation,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Padding(
      padding: MediaQuery.of(sheetContext).viewInsets,
      child: ConfirmSightingSheet(
        animalId: animalId,
        animalName: animalName,
        animalLocation: animalLocation,
      ),
    ),
  );
}

class ConfirmSightingSheet extends ConsumerStatefulWidget {
  final String animalId;
  final String animalName;

  /// The animal's own approximate point, used when no fix arrives in time.
  final GeoPoint animalLocation;

  const ConfirmSightingSheet({
    super.key,
    required this.animalId,
    required this.animalName,
    required this.animalLocation,
  });

  @override
  ConsumerState<ConfirmSightingSheet> createState() =>
      _ConfirmSightingSheetState();
}

class _ConfirmSightingSheetState extends ConsumerState<ConfirmSightingSheet> {
  bool _identified = false;
  HealthObservation? _health;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    // Guarded rather than merely disabled: on a slow device both taps land
    // before the first rebuild, and would write the sighting twice. The same
    // trap Phase 3's publish hit.
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final user = ref.read(authRepositoryProvider).currentUser;
      if (user == null) throw StateError('not signed in');

      final now = DateTime.now();

      // Bounded. Found in device verification: `current()` waits for a GPS
      // fix, which took over thirty seconds on an emulator, and the sheet sat
      // on a spinner the whole time. The `??` fallback only ever caught a
      // null -- never a call that simply had not returned yet. The spec's own
      // words are that a confirmation should take five seconds.
      final fix = await ref
          .read(locationServiceProvider)
          .current()
          .timeout(const Duration(seconds: 4), onTimeout: () => null);

      // A real fix is fuzzed with the animal's id, exactly as capture does, so
      // a confirmation cannot reveal a location the discovery hid. With no fix
      // we reuse the animal's own approximate point, which is already fuzzed
      // -- running it through `approximate` again would walk it a further
      // 150m from the truth on every confirmation.
      final location = fix == null
          ? widget.animalLocation
          : approximate(fix, widget.animalId);

      // Named before the write so the ledger can key its award on the same
      // id. Generating it twice would mean the XP for this confirmation was
      // filed under a sighting that does not exist.
      final sightingId = 'sig-${now.microsecondsSinceEpoch}';

      await ref
          .read(animalRepositoryProvider)
          .confirmSighting(
            Sighting(
              id: sightingId,
              animalId: widget.animalId,
              userId: user.id,
              // No photo. §17 says a sighting *can* include one -- permissive,
              // not mandatory. Requiring one would make this a second capture
              // flow, and confirmations would stop happening.
              photoPath: null,
              location: location,
              health: _health!,
              note: null,
              observedAt: now,
            ),
          );

      await ref
          .read(progressRepositoryProvider)
          .recordConfirmation(
            userId: user.id,
            sightingId: sightingId,
            animalId: widget.animalId,
            day: CalendarDay.of(now),
            at: now,
          );

      // What makes the card update without a restart. The map reads lastSeenAt
      // and the derived count, so it needs invalidating too.
      ref.invalidate(animalProfileProvider(widget.animalId));
      ref.invalidate(nearbyAnimalsProvider);

      unawaited(ref.read(syncControllerProvider.notifier).syncNow());

      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save that sighting. Try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _identified
                ? 'How does ${widget.animalName} look?'
                : 'Is this ${widget.animalName}?',
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          if (!_identified)
            Row(
              children: [
                Expanded(
                  child: SpotlyButton(
                    label: 'No',
                    variant: SpotlyButtonVariant.neutral,
                    onPressed: () {
                      // A different animal is a new discovery, not a
                      // correction to this one.
                      Navigator.of(context).pop();
                      GoRouter.of(context).push('/capture');
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SpotlyButton(
                    label: 'Yes',
                    onPressed: () => setState(() => _identified = true),
                  ),
                ),
              ],
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in HealthObservation.values)
                  ChoiceChip(
                    label: Text(o.label),
                    selected: _health == o,
                    onSelected: (_) => setState(() => _health = o),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // §14, verbatim, at the point of recording -- the same rule
            // Phase 3's capture screen follows.
            Text(
              HealthObservation.disclaimer,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: AppColors.muted,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.injured)),
            ],
            const SizedBox(height: 20),
            SpotlyButton(
              label: 'Confirm sighting',
              loading: _saving,
              // Disabled until an observation is chosen: §32's aggregate
              // health data is the reason a confirmation is worth writing.
              onPressed: (_health == null || _saving) ? null : _save,
            ),
          ],
        ],
      ),
    );
  }
}
