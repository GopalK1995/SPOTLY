import 'package:flutter/material.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

abstract final class AppColors {
  static const primary = Color(0xFF22C55E);
  static const secondary = Color(0xFF38BDF8);
  static const discovery = Color(0xFFFACC15);
  static const surface = Color(0xFFFFFFFF);
  static const background = Color(0xFFF0FDF4);
  static const ink = Color(0xFF0F1E17);

  static Color rarity(RarityTier t) => switch (t) {
        RarityTier.common => const Color(0xFF22C55E),
        RarityTier.uncommon => const Color(0xFF38BDF8),
        RarityTier.rare => const Color(0xFFA855F7),
        RarityTier.epic => const Color(0xFFEC4899),
        RarityTier.legendary => const Color(0xFFF59E0B),
      };
}
