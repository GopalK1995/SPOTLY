import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../friend_providers.dart';
import '../../../shared/field_conduct.dart';
import '../../../shared/widgets/spotly_button.dart';

/// PRD §14's "Bruno is nearby" — a friend's animal close enough to go and see.
///
/// The whole purpose of this widget is to send someone toward an animal, which
/// is exactly why §22's responsible-observation line lives here.
///
/// Distance is a band, never a number: every position is deliberately moved
/// ~150m for privacy, and a metre count derived from it would send someone to
/// the wrong railing.
class NearbyPrompt extends StatelessWidget {
  final List<NearbyFind> finds;

  const NearbyPrompt({super.key, required this.finds});

  /// §22, verbatim.
  /// §22's line, from its one home in [FieldConduct]. Kept as a member so
  /// the existing call sites and tests do not all have to move at once.
  static const responsibly = FieldConduct.responsibly;

  @override
  Widget build(BuildContext context) {
    if (finds.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'NEARBY',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              letterSpacing: 1.1,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 14),
          for (final find in finds)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${find.animal.name} · found by '
                          '${find.friend.user.displayName}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          find.bucket.label,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SpotlyButton(
                    label: 'Find',
                    expand: false,
                    // Small: this row is a nudge to go outside (§16), not the
                    // screen's primary action. At regular size three of these
                    // stacked down the Friends tab out-shouted the animals'
                    // own names.
                    size: SpotlyButtonSize.small,
                    onPressed: () =>
                        GoRouter.of(context).push('/animal/${find.animal.id}'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 2),
          Text(
            responsibly,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.35,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}
