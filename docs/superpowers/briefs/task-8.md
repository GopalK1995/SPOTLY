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

## Task 8: App shell, router and bottom navigation

**Files:**
- Create: `lib/navigation/app_router.dart`, `lib/features/explore/explore_screen.dart`,
  `lib/features/discoveries/discoveries_screen.dart`, `lib/features/friends/friends_screen.dart`,
  `lib/features/profile/profile_screen.dart`, `lib/shared/widgets/empty_state.dart`
- Modify: `lib/main.dart`
- Test: `test/navigation_test.dart`

**Interfaces:**
- Consumes: `AppTheme.light()`
- Produces: `appRouter` (`GoRouter`); `EmptyState({required IconData icon, required String title, required String message})`

- [ ] **Step 1: Write the failing widget test**

```dart
// test/navigation_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/main.dart';

void main() {
  testWidgets('shell shows four tabs and opens on Explore', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: SpotlyApp()));
    await tester.pumpAndSettle();
    expect(find.text('Explore'), findsWidgets);
    expect(find.text('Discoveries'), findsWidgets);
    expect(find.text('Friends'), findsWidgets);
    expect(find.text('Profile'), findsWidgets);
  });
}
```

- [ ] **Step 2: Run and watch it fail.**

- [ ] **Step 3: Implement the shell**

```dart
// lib/shared/widgets/empty_state.dart
import 'package:flutter/material.dart';

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, message;
  const EmptyState({super.key, required this.icon, required this.title, required this.message});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
          ]),
        ),
      );
}
```

```dart
// lib/main.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_theme.dart';
import 'navigation/app_router.dart';

void main() => runApp(const ProviderScope(child: SpotlyApp()));

class SpotlyApp extends StatelessWidget {
  const SpotlyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'Spotly',
        theme: AppTheme.light(),
        routerConfig: appRouter,
        debugShowCheckedModeBanner: false,
      );
}
```

`app_router.dart` uses `StatefulShellRoute.indexedStack` with four branches
(`/explore`, `/discoveries`, `/friends`, `/profile`), initial location `/explore`, and a
`NavigationBar` with icons `map`, `collections_bookmark`, `people`, `person`. The three
non-Explore screens render `EmptyState` with a "Coming soon" message.

- [ ] **Step 4: Run and watch pass** — `flutter test test/navigation_test.dart` → PASS

- [ ] **Step 5: Verify the architecture guard still passes** — `flutter test test/architecture_test.dart` → PASS. It is now guarding real feature files.

- [ ] **Step 6: Commit** — `git add -A && git commit -m "feat: app shell, router and bottom navigation"`

