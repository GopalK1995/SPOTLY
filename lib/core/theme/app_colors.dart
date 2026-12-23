import 'package:flutter/material.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

/// Spotly's palette, dark since 2026-09-06.
///
/// Every value here was measured with a contrast matrix, not chosen by eye, and
/// the legal pairings are recorded in `.tastemaker/style-lock.md`. Two of them
/// bite in practice:
///
/// - **`accent` on `surface` is 4.06, UI-safe only.** Rare purple may carry
///   large text or an icon on a panel, never body copy.
/// - **`text` on `primary` is 2.01, decorative.** A green fill always takes
///   [onPrimary].
///
/// The ground is a green-biased near-black rather than a neutral grey: every
/// card in the reference board sits on a surface darker or more saturated than
/// itself, and a chosen neutral reads differently from an inherited one.
abstract final class AppColors {
  // Ground and structure
  static const bg = Color(0xFF0F1613);
  static const surface = Color(0xFF1B2320);
  static const border = Color(0xFF2C3833);

  // Type
  static const text = Color(0xFFEAF3EC);
  static const muted = Color(0xFF93A79C);

  /// Label colour on any [primary] fill. Never [text]: that pairing is 2.01.
  static const onPrimary = Color(0xFF04220F);

  // Brand
  static const primary = Color(0xFF22C55E);
  static const secondary = Color(0xFF38BDF8);
  static const discovery = Color(0xFFFACC15);

  /// The streak flame, and every bar in the seven-day row.
  ///
  /// Orange rather than [discovery] yellow so a streak never reads as a
  /// rarity: the two appear on the same screen and mean completely different
  /// things. Measured at 5.73 on [surface] and 6.55 on [bg]; a label printed
  /// on an orange fill takes [onPrimary] at 6.04, never [text], which is 2.47.
  static const streak = Color(0xFFF97316);

  /// The dark ground behind streak text, as in the "Best 19" chip.
  ///
  /// **A chip filled with this and nothing else is invisible: 1.02 against
  /// [surface].** No warm fill dark enough to carry [streakOnDark] text can
  /// also separate from a dark green surface -- the whole range from here to
  /// #7C3A00 tops out at 1.88, and lightening further loses the text. So a
  /// chip using this fill MUST also carry a [streak] border, which is what
  /// actually draws its edge at 5.73. Found by measuring, not by looking: on
  /// screen it reads as a slightly warm panel either way.
  static const streakWash = Color(0xFF3A1A00);

  /// Streak text and icons on a dark ground.
  ///
  /// 9.38 on [streakWash] and 9.52 on [surface], so it is safe as body copy
  /// in both places -- unlike [streak] itself, which clears UI thresholds but
  /// sits at 4.93 or below on any warm wash.
  static const streakOnDark = Color(0xFFFDBA74);

  /// A visible injury (§14), and the error state that carries the same weight.
  static const injured = Color(0xFFEF4444);

  /// The fill under a destructive button, and the label printed on it.
  ///
  /// NOT [injured]. That red is a status dot, judged against the ground as a
  /// UI element at 3.0; as a button face it is mid-luminance and carries no
  /// legible label in either direction — white reaches 3.76 and darkening the
  /// red only reaches 4.44 at 76%. This one clears 5.06 for its label while
  /// still standing off the ground at 3.20.
  /// For the few elements that sit on the MAP rather than on the app.
  ///
  /// The map renders light raster tiles, so a marker there still needs a real
  /// shadow to lift off. Everywhere else on the dark ground a shadow is
  /// invisible and separation comes from [border] instead -- which is why this
  /// is a named exception and not a general elevation colour.
  static const shadow = Color(0xFF000000);

  static const danger = Color(0xFFC81E1E);
  static const onDanger = text;

  /// "Not sure" (§14). Grey so an unknown never reads as a verdict.
  static const unknown = Color(0xFF94A3B8);

  /// Kept from Phase 0. The ladder is the game mechanic, and on a dark ground
  /// it finally has something to read against.
  static Color rarity(RarityTier t) => switch (t) {
    RarityTier.common => const Color(0xFF22C55E),
    RarityTier.uncommon => const Color(0xFF38BDF8),
    RarityTier.rare => const Color(0xFFA855F7),
    RarityTier.epic => const Color(0xFFEC4899),
    RarityTier.legendary => const Color(0xFFF59E0B),
  };

  /// A wash of [rarity] for a card face, light enough that [onPrimary]-weight
  /// ink reads on it.
  /// The tier colour, lightened enough to be read as text on the dark ground.
  ///
  /// The raw tier colour is not always legible there: measured against the
  /// 15%-tinted chip it fills, `rare` reaches 3.47 and `epic` 3.86, both under
  /// the 4.5 that 12px label text needs. Green, blue and amber pass unaided,
  /// which is exactly why this was easy to miss by looking.
  static Color rarityOnDark(RarityTier t) =>
      Color.lerp(rarity(t), Colors.white, 0.30)!;
  static Color rarityWash(RarityTier t) =>
      Color.lerp(rarity(t), Colors.white, 0.82)!;

  /// The ink used on a [rarityWash] face.
  static Color rarityInk(RarityTier t) =>
      Color.lerp(rarity(t), Colors.black, 0.72)!;
}
