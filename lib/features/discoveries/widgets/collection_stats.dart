import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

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
            child: _Stat(value: '$discovered', label: 'Discovered'),
          ),
          Expanded(
            child: _Stat(
              value: '$speciesCollected',
              label: 'Species',
              sub: 'of $speciesTotal',
            ),
          ),
          Expanded(
            child: _Stat(value: '$areas', label: 'Areas'),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final String? sub;

  const _Stat({required this.value, required this.label, this.sub});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        value,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 26,
          // Tabular figures so the row does not jitter as counts change width.
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 4),
      Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          color: AppColors.ink.withValues(alpha: 0.55),
        ),
      ),
      if (sub != null)
        Text(
          sub!,
          style: TextStyle(
            fontSize: 11,
            color: AppColors.ink.withValues(alpha: 0.4),
          ),
        ),
    ],
  );
}
