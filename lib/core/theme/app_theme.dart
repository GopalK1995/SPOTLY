import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

abstract final class AppTheme {
  /// Spotly runs dark, and only dark.
  ///
  /// Not a toggle: the app is used outdoors, at dusk, one-handed, and the
  /// photo of the animal is the thing that should glow. A light ground makes
  /// every card fight the photograph.
  ///
  /// [Brightness.dark] is load bearing. Without it `ColorScheme.fromSeed`
  /// derives dark `onSurface`/`onPrimary` values and Material paints near
  /// black text onto the near black surface below.
  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: Brightness.dark,
        primary: AppColors.primary,
        onPrimary: AppColors.onPrimary,
        secondary: AppColors.secondary,
        surface: AppColors.surface,
        onSurface: AppColors.text,
        outline: AppColors.border,
      ),
      scaffoldBackgroundColor: AppColors.bg,
    );

    final display = GoogleFonts.fredoka(
      fontWeight: FontWeight.w600,
      color: AppColors.text,
    );

    return base.copyWith(
      textTheme: GoogleFonts.nunitoTextTheme(base.textTheme)
          .apply(bodyColor: AppColors.text, displayColor: AppColors.text)
          .copyWith(
            displayLarge: display,
            headlineMedium: display,
            titleLarge: display.copyWith(fontWeight: FontWeight.w500),
          ),
      // Elevation 0 with a hairline instead of a shadow. On a #0F1613 ground a
      // drop shadow is invisible anyway, so it only ever cost fill rate; the
      // border is what actually separates the surface from the ground.
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: AppColors.border),
          borderRadius: BorderRadius.circular(22),
        ),
      ),
      // No filledButtonTheme or outlinedButtonTheme here any more.
      //
      // They existed to drag Material's stadium-shaped buttons back to the
      // style lock's radii. Phase 8 replaced every one with SpotlyButton and
      // an architecture test now forbids them returning, so theming a widget
      // the app never builds is config that can only drift out of step with
      // the real button.
      // Material 3 draws the inactive thumb in `colorScheme.outline`, which
      // here is the hairline border colour: on the switch's dark track that
      // is invisible, and on the device the one INTERACTIVE switch read as
      // less available than the two disabled ones beside it. Spelled out per
      // state rather than nudging one token, since `outline` is doing its own
      // job correctly elsewhere.
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return AppColors.muted.withValues(alpha: 0.38);
          }
          return states.contains(WidgetState.selected)
              ? AppColors.onPrimary
              : AppColors.muted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return AppColors.surface.withValues(alpha: 0.5);
          }
          return states.contains(WidgetState.selected)
              ? AppColors.primary
              : AppColors.surface;
        }),
        trackOutlineColor: const WidgetStatePropertyAll(AppColors.border),
      ),
      // The default snack bar is a light slab, which on this ground looks like
      // a piece of another app. It carries the refusal message, so it is the
      // last thing that should look like a glitch.
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surface,
        contentTextStyle: const TextStyle(color: AppColors.text, fontSize: 14),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: AppColors.border),
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        space: 1,
        thickness: 1,
      ),
    );
  }
}
