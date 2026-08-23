import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:spotly/core/theme/app_colors.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

void main() {
  test('palette matches the spec exactly', () {
    expect(AppColors.primary, const Color(0xFF22C55E));
    expect(AppColors.background, const Color(0xFFF0FDF4));
    expect(AppColors.ink, const Color(0xFF0F1E17));
  });

  test('every rarity tier has a distinct colour', () {
    final colours = RarityTier.values.map(AppColors.rarity).toSet();
    expect(colours.length, RarityTier.values.length);
    expect(AppColors.rarity(RarityTier.legendary), const Color(0xFFF59E0B));
  });
}
