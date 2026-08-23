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

## Task 7: Tile provider abstraction

**Files:**
- Create: `lib/core/maps/tile_provider.dart`, `lib/core/maps/protomaps_tile_provider.dart`
- Test: `test/tile_provider_test.dart`

**Interfaces:**
- Produces: `abstract interface class SpotlyTileProvider { String get urlTemplate; String get attribution; int get maxZoom; }`

- [ ] **Step 1: Write the failing test**

```dart
// test/tile_provider_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/maps/protomaps_tile_provider.dart';

void main() {
  test('provider exposes a template, attribution and max zoom', () {
    const p = ProtomapsTileProvider();
    expect(p.urlTemplate, contains('{z}'));
    expect(p.urlTemplate, contains('{x}'));
    expect(p.urlTemplate, contains('{y}'));
    expect(p.attribution.toLowerCase(), contains('openstreetmap'));
    expect(p.maxZoom, greaterThanOrEqualTo(14));
  });
}
```

- [ ] **Step 2: Run and watch it fail.**

- [ ] **Step 3: Implement**

```dart
// lib/core/maps/tile_provider.dart
abstract interface class SpotlyTileProvider {
  String get urlTemplate;
  String get attribution;
  int get maxZoom;
}
```

```dart
// lib/core/maps/protomaps_tile_provider.dart
import 'tile_provider.dart';

/// Phase 0 default. No API key, no quota, works offline once the
/// .pmtiles extract is bundled. Swap this class to change providers —
/// nothing in lib/features/ knows which implementation is in use.
class ProtomapsTileProvider implements SpotlyTileProvider {
  const ProtomapsTileProvider();

  @override
  String get urlTemplate => 'http://localhost:8080/tiles/{z}/{x}/{y}.png';
  @override
  String get attribution => '© OpenStreetMap contributors';
  @override
  int get maxZoom => 18;
}
```

- [ ] **Step 4: Run and watch pass** — PASS

- [ ] **Step 5: Commit** — `git add -A && git commit -m "feat: tile provider abstraction with Protomaps default"`

