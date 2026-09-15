import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/animal.dart';
import '../../../shared/models/rarity_tier.dart';
import '../../../shared/widgets/animal_photo.dart';

/// A map marker: a circular animal photo ringed in its rarity colour, with
/// a soft drop shadow and a bounce-in entrance.
///
/// Per the Phase 0 design spec, mock photo assets do not exist on disk yet —
/// [Image.asset] is given an [Image.errorBuilder] so a missing file falls
/// back to a plain coloured circle instead of crashing the map.
class AnimalMarker extends StatelessWidget {
  static const double size = 56;
  static const double ringWidth = 4;

  final Animal animal;
  final RarityTier tier;
  final VoidCallback onTap;

  const AnimalMarker({
    super.key,
    required this.animal,
    required this.tier,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ringColor = AppColors.rarity(tier);

    return GestureDetector(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.6, end: 1.0),
        duration: const Duration(milliseconds: 400),
        curve: Curves.elasticOut,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ringColor, width: ringWidth),
            boxShadow: [
              BoxShadow(
                color: AppColors.shadow.withValues(alpha: 0.30),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipOval(
            child: AnimalPhoto(
              path: animal.photoUrl,
              fit: BoxFit.cover,
              fallback: () => Container(
                color: ringColor.withValues(alpha: 0.25),
                alignment: Alignment.center,
                child: Icon(Icons.pets, color: ringColor, size: size * 0.5),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
