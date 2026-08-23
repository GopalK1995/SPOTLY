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

## Task 9: Explore map with markers and clustering

**Files:**
- Create: `lib/features/explore/explore_providers.dart`, `lib/features/explore/widgets/animal_marker.dart`
- Modify: `lib/features/explore/explore_screen.dart`
- Test: `test/marker_test.dart`

**Interfaces:**
- Consumes: `AnimalRepository`, `LocationService`, `SpotlyTileProvider`, `AppColors.rarity`
- Produces: `animalRepositoryProvider`, `locationServiceProvider`, `tileProviderProvider`, `nearbyAnimalsProvider`; `AnimalMarker({required Animal animal, required RarityTier tier, required VoidCallback onTap})`

- [ ] **Step 1: Write the failing marker test**

```dart
// test/marker_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/explore/widgets/animal_marker.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

void main() {
  testWidgets('marker paints the rarity ring and responds to tap', (tester) async {
    var tapped = false;
    final animal = Animal(id: 'a1', name: 'Bruno', speciesId: 's1',
        approxLocation: const GeoPoint(lat: 12.9, lng: 77.6),
        photoUrl: 'assets/mock/dog.jpg', sightingCount: 2, lastSeenAt: DateTime(2026));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: AnimalMarker(
        animal: animal, tier: RarityTier.legendary, onTap: () => tapped = true)))));

    await tester.tap(find.byType(AnimalMarker));
    expect(tapped, isTrue);
  });
}
```

- [ ] **Step 2: Run and watch it fail.**

- [ ] **Step 3: Build the marker**

A 56×56 circular photo, a 4px ring in `AppColors.rarity(tier)`, a soft drop shadow, and a
`TweenAnimationBuilder` scale from 0.6→1.0 with `Curves.elasticOut` over 400ms. Wrap in
`GestureDetector(onTap: onTap)`. Use `Image.asset` with an `errorBuilder` falling back to a
coloured circle so missing mock images never crash the map.

- [ ] **Step 4: Wire the providers**

```dart
// lib/features/explore/explore_providers.dart — providers only, no vendor imports in features
final animalRepositoryProvider = Provider<AnimalRepository>((ref) =>
    throw UnimplementedError('overridden in main()'));
final locationServiceProvider = Provider<LocationService>((ref) =>
    throw UnimplementedError('overridden in main()'));
final tileProviderProvider = Provider<SpotlyTileProvider>((ref) =>
    throw UnimplementedError('overridden in main()'));

final nearbyAnimalsProvider = FutureProvider<List<Animal>>((ref) async {
  final repo = ref.watch(animalRepositoryProvider);
  final loc = await ref.watch(locationServiceProvider).current();
  final centre = loc ?? const GeoPoint(lat: 12.9716, lng: 77.5946);
  return repo.nearby(centre: centre, radiusMetres: 50000);
});
```

Concrete implementations are supplied in `main()` via `ProviderScope(overrides: [...])`. This is
what keeps `lib/features/` free of Drift, geolocator and flutter_map imports.

- [ ] **Step 5: Build the map screen**

`ExploreScreen` watches `nearbyAnimalsProvider`, renders `FlutterMap` with a `TileLayer` built
from `tileProviderProvider`, and a `MarkerClusterLayerWidget` whose markers are `AnimalMarker`.
Tapping a marker opens a `showModalBottomSheet` with the animal's photo, name, species, sighting
count and last-seen date, rounded 28px per the design.

**Note:** `flutter_map` is imported here. `ExploreScreen` lives under `lib/features/`, so the
architecture test will fail. Resolve by moving the map widget to
`lib/core/maps/spotly_map_view.dart` and having `ExploreScreen` pass it data — the feature keeps
layout and state, `core` owns the vendor widget. Do not weaken the test.

- [ ] **Step 6: Run everything** — `flutter analyze` clean, `flutter test` green (including the architecture guard)

- [ ] **Step 7: Run on the emulator**

```powershell
$env:PATH = "C:\Users\Admin\dev-sdks\flutter\bin;" + $env:PATH
flutter run -d emulator-5554
```

Verify: map renders · markers appear with rarity rings · clustering at low zoom · tap opens sheet.

- [ ] **Step 8: Commit** — `git add -A && git commit -m "feat: explore map with animal markers, clustering and detail sheet"`

