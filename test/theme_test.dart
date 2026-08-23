import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:spotly/core/theme/app_colors.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

void main() {
  // Every value from the spec's Global Constraints is asserted individually.
  // A set-size / "all distinct" check is NOT sufficient: mutation testing during
  // review proved a wrong-but-still-distinct rarity colour passed silently.
  test('palette matches the spec exactly', () {
    expect(AppColors.primary, const Color(0xFF22C55E));
    expect(AppColors.secondary, const Color(0xFF38BDF8));
    expect(AppColors.discovery, const Color(0xFFFACC15));
    expect(AppColors.surface, const Color(0xFFFFFFFF));
    expect(AppColors.background, const Color(0xFFF0FDF4));
    expect(AppColors.ink, const Color(0xFF0F1E17));
  });

  test('every rarity tier maps to its exact spec colour', () {
    expect(AppColors.rarity(RarityTier.common), const Color(0xFF22C55E));
    expect(AppColors.rarity(RarityTier.uncommon), const Color(0xFF38BDF8));
    expect(AppColors.rarity(RarityTier.rare), const Color(0xFFA855F7));
    expect(AppColors.rarity(RarityTier.epic), const Color(0xFFEC4899));
    expect(AppColors.rarity(RarityTier.legendary), const Color(0xFFF59E0B));
  });

  test('rarity tiers are mutually distinct', () {
    final colours = RarityTier.values.map(AppColors.rarity).toSet();
    expect(colours.length, RarityTier.values.length);
  });
}
