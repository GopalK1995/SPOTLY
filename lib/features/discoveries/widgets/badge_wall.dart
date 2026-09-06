import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/earned_badge.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The seeded `icon` strings, mapped once.
///
/// An unknown string renders the fallback rather than throwing: badge
/// definitions live in data, and data can name an icon this build has never
/// heard of.
const _icons = {
  'star': Icons.star_rounded,
  'collection': Icons.collections_bookmark_rounded,
  'bird': Icons.flutter_dash_rounded,
  'sparkle': Icons.auto_awesome_rounded,
  'map': Icons.map_rounded,
  'hands': Icons.volunteer_activism_rounded,
  'people': Icons.people_alt_rounded,
};

/// PRD §20's seven badges.
///
/// Earned ones are gold with the date they unlocked. Unearned ones show
/// progress. Locked ones — those needing a feature that does not exist yet —
/// say so instead, because a bar stuck at 0/10 with no way to move it reads as
/// broken rather than as a goal.
class BadgeWall extends StatelessWidget {
  final List<EarnedBadge> badges;

  const BadgeWall({super.key, required this.badges});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'BADGES',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              letterSpacing: 1.1,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 16),
          for (final badge in badges)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _Row(badge: badge),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final EarnedBadge badge;
  const _Row({required this.badge});

  @override
  Widget build(BuildContext context) {
    final earned = badge.earned;
    final colour = earned ? AppColors.discovery : AppColors.unknown;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colour.withValues(alpha: earned ? 0.22 : 0.12),
          ),
          child: Icon(
            _icons[badge.icon] ?? Icons.military_tech_rounded,
            size: 20,
            color: earned ? colour : colour.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                badge.name,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: earned
                      ? AppColors.ink
                      : AppColors.ink.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _subtitle(badge),
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.ink.withValues(alpha: 0.55),
                ),
              ),
              if (!earned && !badge.locked) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    // Guarded, not because target is ever zero today, but
                    // because a badge whose target became zero would paint NaN
                    // and log nothing.
                    value: badge.target == 0
                        ? 0
                        : (badge.progress / badge.target).clamp(0.0, 1.0),
                    minHeight: 5,
                    backgroundColor: AppColors.background,
                    valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (earned)
          Icon(Icons.check_circle_rounded, size: 18, color: AppColors.primary)
        else if (!badge.locked)
          Text(
            '${badge.progress}/${badge.target}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.ink.withValues(alpha: 0.45),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }

  static String _subtitle(EarnedBadge badge) {
    if (badge.locked) return 'Coming with Friends';
    final at = badge.earnedAt;
    if (badge.earned && at != null) {
      return 'Earned ${at.day} ${_months[at.month - 1]}';
    }
    // Earned but undated: the row was lost, which costs a date and not the
    // badge.
    if (badge.earned) return 'Earned';
    return badge.description;
  }
}
