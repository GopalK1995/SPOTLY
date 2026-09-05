import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/health_observation.dart';

/// What the community has observed about this animal's health.
///
/// Proportional bars rather than a pie: with four states and often a single
/// sighting, a pie chart of one slice communicates nothing.
class ObservationBars extends StatelessWidget {
  final Map<HealthObservation, int> counts;
  const ObservationBars({super.key, required this.counts});

  static const _colors = {
    HealthObservation.healthy: AppColors.primary,
    HealthObservation.needsAttention: AppColors.discovery,
    HealthObservation.injured: AppColors.injured,
    HealthObservation.notSure: AppColors.unknown,
  };

  @override
  Widget build(BuildContext context) {
    final total = counts.values.fold(0, (a, b) => a + b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final state in HealthObservation.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                // 150 wide and two lines allowed: §14's longest label is
                // "Looks weak / needs attention", which ellipsises to nonsense
                // in anything narrower.
                SizedBox(
                  width: 150,
                  child: Text(
                    state.label,
                    style: const TextStyle(fontSize: 13, height: 1.2),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      // Guarding `total`, not the count: 0/0 is NaN, which
                      // paints nothing and logs nothing.
                      value: total == 0 ? 0 : (counts[state] ?? 0) / total,
                      minHeight: 8,
                      backgroundColor: AppColors.background,
                      valueColor: AlwaysStoppedAnimation(_colors[state]!),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 22,
                  child: Text(
                    '${counts[state] ?? 0}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        // §14, verbatim. These are community observations, and the card must
        // never read as a veterinary opinion.
        Text(
          HealthObservation.disclaimer,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.35,
            color: AppColors.ink.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }
}
