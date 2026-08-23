# Spotly Phase 0 + Explore Map Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A running Flutter app on Android showing a stylised map with ~30 seeded animal markers that cluster and open a detail sheet, on a swappable-infrastructure foundation.

**Architecture:** Three layers with a one-way dependency arrow — widgets watch Riverpod providers, providers call pure-Dart repository interfaces, interfaces are implemented by data sources (Drift, tiles, geolocator). No feature file may import a vendor package.

**Tech Stack:** Flutter 3.47.1 · Dart 3.13.1 · Riverpod (code-gen) · Drift/SQLite · go_router · flutter_map · geolocator · Protomaps tiles

**Spec:** `docs/superpowers/specs/2026-08-23-spotly-phase0-map-design.md`

## Global Constraints

- Flutter SDK at `C:\Users\Admin\dev-sdks\flutter\bin` — **not on global PATH**. Every shell must prepend it.
- Java at `C:\Users\Admin\dev-sdks\jdk-21.0.12.1+1`; Android SDK at `C:\Users\Admin\dev-sdks\android-sdk`.
- Target device: `emulator-5554` (Pixel 7, Android 16, API 36).
- **Feature code must never import infrastructure or vendor packages.** Files under `lib/features/` may import only domain models, repository/service interfaces, and Riverpod providers.
- **No mocking framework.** Every repository interface is tested with hand-written fakes.
- **No paid service or API key** may be required to run or test this phase.
- Palette: primary `#22C55E` · secondary `#38BDF8` · discovery `#FACC15` · surface `#FFFFFF` · background `#F0FDF4` · ink `#0F1E17`.
- Rarity: common `#22C55E` · uncommon `#38BDF8` · rare `#A855F7` · epic `#EC4899` · legendary `#F59E0B`.
- Fonts: headings **Fredoka**, body **Nunito**, both SIL OFL.

---


---

## Task 1: Project scaffold, theme, and CI

**Files:**
- Create: `spotly/` Flutter project at repo root
- Create: `lib/core/theme/app_colors.dart`, `lib/core/theme/app_theme.dart`
- Create: `.github/workflows/ci.yml`
- Test: `test/theme_test.dart`

**Interfaces:**
- Produces: `AppColors.primary`, `AppColors.secondary`, `AppColors.discovery`, `AppColors.surface`, `AppColors.background`, `AppColors.ink`, `AppColors.rarity(RarityTier)` → `Color`; `AppTheme.light()` → `ThemeData`

- [ ] **Step 1: Scaffold the project**

```powershell
$env:PATH = "C:\Users\Admin\dev-sdks\flutter\bin;" + $env:PATH
cd C:\Users\Admin\Documents\GitHub\spotly
flutter create --org tech.spotly --project-name spotly --platforms android,ios .
```

- [ ] **Step 2: Add dependencies**

```powershell
flutter pub add flutter_riverpod riverpod_annotation go_router drift drift_flutter flutter_map latlong2 geolocator google_fonts
flutter pub add --dev build_runner riverpod_generator drift_dev flutter_lints integration_test
```

- [ ] **Step 3: Write the failing theme test**

```dart
// test/theme_test.dart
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
```

- [ ] **Step 4: Run it and watch it fail**

Run: `flutter test test/theme_test.dart`
Expected: FAIL — `app_colors.dart` does not exist.

- [ ] **Step 5: Write the minimal implementation**

```dart
// lib/shared/models/rarity_tier.dart
enum RarityTier { common, uncommon, rare, epic, legendary }
```

```dart
// lib/core/theme/app_colors.dart
import 'package:flutter/material.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

abstract final class AppColors {
  static const primary    = Color(0xFF22C55E);
  static const secondary  = Color(0xFF38BDF8);
  static const discovery  = Color(0xFFFACC15);
  static const surface    = Color(0xFFFFFFFF);
  static const background = Color(0xFFF0FDF4);
  static const ink        = Color(0xFF0F1E17);

  static Color rarity(RarityTier t) => switch (t) {
        RarityTier.common    => Color(0xFF22C55E),
        RarityTier.uncommon  => Color(0xFF38BDF8),
        RarityTier.rare      => Color(0xFFA855F7),
        RarityTier.epic      => Color(0xFFEC4899),
        RarityTier.legendary => Color(0xFFF59E0B),
      };
}
```

```dart
// lib/core/theme/app_theme.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

abstract final class AppTheme {
  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.secondary,
        surface: AppColors.surface,
      ),
      scaffoldBackgroundColor: AppColors.background,
    );
    return base.copyWith(
      textTheme: GoogleFonts.nunitoTextTheme(base.textTheme).copyWith(
        displayLarge: GoogleFonts.fredoka(fontWeight: FontWeight.w600, color: AppColors.ink),
        headlineMedium: GoogleFonts.fredoka(fontWeight: FontWeight.w600, color: AppColors.ink),
        titleLarge: GoogleFonts.fredoka(fontWeight: FontWeight.w500, color: AppColors.ink),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 6,
        shadowColor: AppColors.ink.withValues(alpha: 0.12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    );
  }
}
```

- [ ] **Step 6: Run tests and watch them pass**

Run: `flutter test test/theme_test.dart` — Expected: PASS (2 tests)

- [ ] **Step 7: Add CI**

```yaml
# .github/workflows/ci.yml
name: CI
on: [push, pull_request]
jobs:
  analyze-and-test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { flutter-version: '3.47.1', channel: stable }
      - run: flutter pub get
      - run: flutter analyze
      - run: flutter test
```

- [ ] **Step 8: Commit**

```bash
git add -A && git commit -m "feat: scaffold Flutter project, design tokens and CI"
```

