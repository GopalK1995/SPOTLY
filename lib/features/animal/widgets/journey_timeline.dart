import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/animal_profile.dart';

/// The animal's history, oldest first — PRD §17's "Bruno's Journey".
///
/// A hand-drawn rail rather than a package: it is a column with a line down
/// the left side, and a dependency for that is a dependency to maintain.
class JourneyTimeline extends StatelessWidget {
  final List<JourneyEntry> journey;
  final String animalName;
  final String Function(DateTime) formatDate;

  const JourneyTimeline({
    super.key,
    required this.journey,
    required this.animalName,
    required this.formatDate,
  });

  @override
  Widget build(BuildContext context) {
    if (journey.isEmpty) {
      return Text(
        'No sightings yet. Be the first to spot $animalName.',
        style: TextStyle(
          fontSize: 13,
          color: AppColors.ink.withValues(alpha: 0.55),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < journey.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(top: 5),
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      // The last entry has nothing below it, so it gets no
                      // rail — otherwise the line dangles past the final dot.
                      if (i != journey.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            color: AppColors.primary.withValues(alpha: 0.25),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: i == journey.length - 1 ? 0 : 18,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${formatDate(journey[i].sighting.observedAt)} — '
                          '${journey[i].observerName} '
                          '${i == 0 ? 'found' : 'spotted'} $animalName',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          journey[i].sighting.health.label,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.ink.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
