import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/progress_summary.dart';

/// Who you are and how far through the level you are, on one green card.
///
/// The bright face on the dark ground is the palette's whole idea: this is
/// the one card on the screen that is about the person, so it is the one that
/// is lit.
class LevelCard extends StatelessWidget {
  final String displayName;
  final String? photoUrl;

  /// "Spotting since August", already formatted. Passed in rather than
  /// computed here so the month names stay in one place.
  final String since;

  final ProgressSummary progress;

  const LevelCard({
    super.key,
    required this.displayName,
    required this.photoUrl,
    required this.since,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final photo = photoUrl;
    final hasPhoto = photo != null && photo.isNotEmpty;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.onPrimary,
                  image: hasPhoto
                      ? DecorationImage(
                          image: NetworkImage(photo),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                alignment: Alignment.center,
                child: hasPhoto
                    ? null
                    : Text(
                        _initial,
                        style: const TextStyle(
                          fontFamily: 'Fredoka',
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Fredoka',
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: AppColors.onPrimary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      since,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        // Ink at reduced opacity rather than a lighter green:
                        // a tint of the FACE would drop under the contrast
                        // floor, while a tint of the INK stays above it.
                        color: AppColors.onPrimary.withValues(alpha: 0.74),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                'Level ${progress.level}',
                style: const TextStyle(
                  fontFamily: 'Fredoka',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '${progress.xp} / ${progress.levelCeiling} XP',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: AppColors.onPrimary.withValues(alpha: 0.74),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: progress.levelFraction,
              minHeight: 10,
              backgroundColor: AppColors.onPrimary.withValues(alpha: 0.22),
              valueColor: const AlwaysStoppedAnimation(AppColors.onPrimary),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            _nextLine,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.onPrimary.withValues(alpha: 0.74),
            ),
          ),
        ],
      ),
    );
  }

  String get _initial {
    final name = displayName.trim();
    if (name.isEmpty) return '?';
    return name.characters.first.toUpperCase();
  }

  /// "220 XP to Level 7. That is about two confirmations."
  ///
  /// The second sentence is the point. A bare number tells somebody how far
  /// away they are; naming the action tells them whether it is worth doing
  /// today, which is the only reason to print a threshold at all.
  String get _nextLine {
    final remaining = progress.toNextLevel;
    final next = progress.level + 1;
    // 20 XP a confirmation. Rounded UP, because promising two and needing
    // three is the one direction that disappoints.
    final confirmations = (remaining / 20).ceil();
    final how = switch (confirmations) {
      1 => 'That is one confirmation.',
      _ => 'That is about $confirmations confirmations.',
    };
    return '$remaining XP to Level $next. $how';
  }
}
