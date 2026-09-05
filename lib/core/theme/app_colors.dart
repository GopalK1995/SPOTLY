import 'package:flutter/material.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

abstract final class AppColors {
  static const primary = Color(0xFF22C55E);
  static const secondary = Color(0xFF38BDF8);
  static const discovery = Color(0xFFFACC15);
  static const surface = Color(0xFFFFFFFF);
  static const background = Color(0xFFF0FDF4);
  static const ink = Color(0xFF0F1E17);

  /// A visible injury (§14), and the error state that carries the same weight.
  /// Red is the only reading of it, and the four observation states have to be
  /// distinguishable at a glance in a bar chart.
  static const injured = Color(0xFFEF4444);

  /// "Not sure" (§14) — deliberately grey, so an unknown never reads as a
  /// verdict.
  static const unknown = Color(0xFF94A3B8);

  static Color rarity(RarityTier t) => switch (t) {
    RarityTier.common => const Color(0xFF22C55E),
    RarityTier.uncommon => const Color(0xFF38BDF8),
    RarityTier.rare => const Color(0xFFA855F7),
    RarityTier.epic => const Color(0xFFEC4899),
    RarityTier.legendary => const Color(0xFFF59E0B),
  };
}
