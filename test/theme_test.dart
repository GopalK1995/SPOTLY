import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/theme/app_colors.dart';
import 'package:spotly/core/theme/app_theme.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

/// WCAG 2.1 relative luminance.
double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

/// WCAG contrast ratio, 1.0 (identical) to 21.0 (black on white).
double _contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  // AppTheme.dark() builds GoogleFonts text styles, which reach for the
  // binding. Harmless here, but it prints a wall of warning at every run.
  TestWidgetsFlutterBinding.ensureInitialized();

  // Every value from the spec's Global Constraints is asserted individually.
  // A set-size / "all distinct" check is NOT sufficient: mutation testing during
  // review proved a wrong-but-still-distinct rarity colour passed silently.
  test('palette matches the spec exactly', () {
    expect(AppColors.bg, const Color(0xFF0F1613));
    expect(AppColors.surface, const Color(0xFF1B2320));
    expect(AppColors.border, const Color(0xFF2C3833));
    expect(AppColors.text, const Color(0xFFEAF3EC));
    expect(AppColors.muted, const Color(0xFF93A79C));
    expect(AppColors.onPrimary, const Color(0xFF04220F));
    expect(AppColors.primary, const Color(0xFF22C55E));
    expect(AppColors.secondary, const Color(0xFF38BDF8));
    expect(AppColors.discovery, const Color(0xFFFACC15));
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

  // The style lock records which colours may legally touch. Recording it in
  // markdown does not stop anyone pairing them wrongly in a widget, so the
  // contract is measured here instead. These numbers are computed, not copied:
  // change a hex above and the arithmetic below re-runs against it.
  group('contrast contract', () {
    void textSafe(String pair, Color fg, Color bg) => expect(
      _contrast(fg, bg),
      greaterThanOrEqualTo(4.5),
      reason: '$pair must clear WCAG AA for body text',
    );

    test('body text clears AA on both grounds', () {
      textSafe('text/bg', AppColors.text, AppColors.bg);
      textSafe('text/surface', AppColors.text, AppColors.surface);
    });

    test('muted text clears AA, which is why it is not darker', () {
      // #7C8F84 was the first choice and reached only 4.68 on bg, 3.9 on
      // surface. Muted is the label colour under every stat in the app, so it
      // is body text and AA applies to it in full.
      textSafe('muted/bg', AppColors.muted, AppColors.bg);
      textSafe('muted/surface', AppColors.muted, AppColors.surface);
    });

    test('a filled primary button is legible', () {
      // The reason [AppColors.onPrimary] exists. See the negative case below.
      textSafe('onPrimary/primary', AppColors.onPrimary, AppColors.primary);
    });

    test('text on primary is illegal, and stays measured as illegal', () {
      // 2.01. Not a warning to remember: a failing assertion if anyone
      // "simplifies" onPrimary away and lets the default ink land here.
      expect(_contrast(AppColors.text, AppColors.primary), lessThan(3.0));
    });

    test('accents read against the ground as UI, not as text', () {
      for (final entry in {
        'primary': AppColors.primary,
        'secondary': AppColors.secondary,
        'discovery': AppColors.discovery,
        'injured': AppColors.injured,
      }.entries) {
        expect(
          _contrast(entry.value, AppColors.bg),
          greaterThanOrEqualTo(3.0),
          reason: '${entry.key} is used for icons and fills on bg',
        );
      }
    });

    test('every card stock prints legible ink on its own wash', () {
      // The specimen card prints rarityInk on rarityWash for all five tiers.
      // Legendary amber is the tight one; it is generated, so it is checked.
      for (final tier in RarityTier.values) {
        textSafe(
          '$tier ink/wash',
          AppColors.rarityInk(tier),
          AppColors.rarityWash(tier),
        );
      }
    });

    test('a rarity label is legible on the chip it fills', () {
      // The chip paints the tier colour at 15% over the surface and prints a
      // label on it. Composited here rather than assumed, because the failure
      // was invisible by inspection: three of the five tiers clear 4.5 with
      // the raw colour, and only rare (3.47) and epic (3.86) did not.
      for (final tier in RarityTier.values) {
        final chip = Color.alphaBlend(
          AppColors.rarity(tier).withValues(alpha: 0.15),
          AppColors.surface,
        );
        expect(
          _contrast(AppColors.rarityOnDark(tier), chip),
          greaterThanOrEqualTo(4.5),
          reason: '$tier label on its own chip',
        );
      }
    });

    test('an off switch still shows its thumb', () {
      // Found on the device, not in the suite: Material 3 draws the inactive
      // thumb in `colorScheme.outline`, which here is the hairline border
      // colour. The one interactive switch on the notifications screen read
      // as less available than the two disabled ones beside it.
      //
      // Resolved through the theme rather than against the hexes, so this
      // fails if someone deletes the switchTheme and the defaults come back.
      final switches = AppTheme.dark().switchTheme;
      Color thumb(Set<WidgetState> states) =>
          switches.thumbColor!.resolve(states)!;
      Color track(Set<WidgetState> states) =>
          switches.trackColor!.resolve(states)!;

      // 3.0, not 4.5: a switch thumb is a UI element, not text.
      expect(
        _contrast(thumb(const {}), track(const {})),
        greaterThanOrEqualTo(3.0),
        reason: 'an off switch must be visibly off, not blank',
      );
      expect(
        _contrast(
          thumb(const {WidgetState.selected}),
          track(const {WidgetState.selected}),
        ),
        greaterThanOrEqualTo(3.0),
        reason: 'an on switch too',
      );
    });

    test('a disabled switch reads dimmer than an enabled one', () {
      // The actual complaint on the device was ordering, not absolute
      // contrast: whatever the numbers, disabled has to recede relative to
      // enabled, or the screen tells the user the wrong thing about what they
      // can touch.
      final switches = AppTheme.dark().switchTheme;
      final ground = AppColors.bg;

      // Composited, because the disabled colour is translucent and
      // `_contrast` reads raw channels. Measuring it uncomposited returns the
      // enabled colour's own ratio and the comparison passes for both, which
      // is how the first version of this test came out green against a theme
      // that had no disabled state at all.
      double onGround(Set<WidgetState> states) => _contrast(
        Color.alphaBlend(switches.thumbColor!.resolve(states)!, ground),
        ground,
      );

      expect(
        onGround(const {WidgetState.disabled}),
        lessThan(onGround(const {})),
      );
    });

    test('the wash stays pale enough to read as card stock', () {
      // Contrast alone does not pin this down: mutation testing showed the
      // wash can be flattened from 82% toward white to 30% and every AA check
      // above still passes, because the ink is darkened far enough to carry
      // it. What breaks at 30% is not legibility but the card -- a saturated
      // face stops reading as printed stock and the tier chip, which inverts
      // to wash-on-ink, loses its footing. So the intent is asserted directly.
      for (final tier in RarityTier.values) {
        expect(
          _luminance(AppColors.rarityWash(tier)),
          greaterThan(0.6),
          reason: '$tier wash must be a pale stock, not a saturated fill',
        );
        expect(
          _luminance(AppColors.rarityInk(tier)),
          lessThan(0.1),
          reason: '$tier ink must be near-black to print on that stock',
        );
      }
    });
  });
}
