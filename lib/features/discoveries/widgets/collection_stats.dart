import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/motion.dart';

/// The three figures at the top of the field guide.
///
/// Stays visible at zero. §18's "collection progress" is meaningful precisely
/// because it starts there, and hiding the row on an empty collection would
/// make a correct state look like a broken one.
class CollectionStats extends StatelessWidget {
  final int discovered;
  final int speciesCollected;
  final int speciesTotal;
  final int areas;

  const CollectionStats({
    super.key,
    required this.discovered,
    required this.speciesCollected,
    required this.speciesTotal,
    required this.areas,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      child: Row(
        children: [
          Expanded(
            child: _Stat(value: discovered, label: 'Discovered'),
          ),
          Expanded(
            child: _Stat(
              value: speciesCollected,
              label: 'Species',
              sub: 'of $speciesTotal',
            ),
          ),
          Expanded(
            child: _Stat(value: areas, label: 'Areas'),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final int value;
  final String label;
  final String? sub;

  const _Stat({required this.value, required this.label, this.sub});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      // Counts up on entry. Tabular figures matter more here than anywhere
      // else in the app: without them the row physically jitters as the
      // number climbs through digits of different widths.
      CountUp(
        value: value,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 26,
          color: AppColors.text,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 4),
      Text(label, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
      if (sub != null)
        // 12, not 11: the style lock puts the floor at 12 and this was the
        // last thing under it.
        Text(sub!, style: TextStyle(fontSize: 12, color: AppColors.muted)),
    ],
  );
}
