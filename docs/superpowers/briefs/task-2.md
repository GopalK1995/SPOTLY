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

## Task 2: Domain models (pure Dart)

**Files:**
- Create: `lib/shared/models/species.dart`, `animal.dart`, `sighting.dart`, `geo_point.dart`
- Test: `test/models_test.dart`

**Interfaces:**
- Produces: `GeoPoint({required double lat, required double lng})`; `Species({required String id, required String name, required String category, required RarityTier rarity, required String icon})`; `Animal({required String id, required String name, required String speciesId, required GeoPoint approxLocation, required String photoUrl, required int sightingCount, required DateTime lastSeenAt})`; `Sighting({required String id, required String animalId, required String userId, required DateTime observedAt, String? note})`

- [ ] **Step 1: Write the failing test**

```dart
// test/models_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/species.dart';

void main() {
  test('GeoPoint holds coordinates and compares by value', () {
    expect(const GeoPoint(lat: 12.9, lng: 77.6), const GeoPoint(lat: 12.9, lng: 77.6));
  });

  test('Animal exposes the fields the map needs', () {
    final a = Animal(
      id: 'a1', name: 'Bruno', speciesId: 's1',
      approxLocation: const GeoPoint(lat: 12.9, lng: 77.6),
      photoUrl: 'assets/mock/dog1.jpg', sightingCount: 3,
      lastSeenAt: DateTime(2026, 8, 23),
    );
    expect(a.name, 'Bruno');
    expect(a.sightingCount, 3);
  });

  test('Species carries a rarity tier', () {
    const s = Species(id: 's1', name: 'Street Dog', category: 'Mammal',
        rarity: RarityTier.common, icon: 'dog');
    expect(s.rarity, RarityTier.common);
  });
}
```

- [ ] **Step 2: Run it and watch it fail** — `flutter test test/models_test.dart` → FAIL, files missing.

- [ ] **Step 3: Write the models**

```dart
// lib/shared/models/geo_point.dart
class GeoPoint {
  final double lat;
  final double lng;
  const GeoPoint({required this.lat, required this.lng});

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.lat == lat && other.lng == lng;
  @override
  int get hashCode => Object.hash(lat, lng);
}
```

```dart
// lib/shared/models/species.dart
import 'rarity_tier.dart';

class Species {
  final String id, name, category, icon;
  final RarityTier rarity;
  const Species({required this.id, required this.name, required this.category,
      required this.rarity, required this.icon});
}
```

```dart
// lib/shared/models/animal.dart
import 'geo_point.dart';

class Animal {
  final String id, name, speciesId, photoUrl;
  final GeoPoint approxLocation;
  final int sightingCount;
  final DateTime lastSeenAt;
  const Animal({required this.id, required this.name, required this.speciesId,
      required this.approxLocation, required this.photoUrl,
      required this.sightingCount, required this.lastSeenAt});
}
```

```dart
// lib/shared/models/sighting.dart
class Sighting {
  final String id, animalId, userId;
  final DateTime observedAt;
  final String? note;
  const Sighting({required this.id, required this.animalId, required this.userId,
      required this.observedAt, this.note});
}
```

- [ ] **Step 4: Run and watch pass** — `flutter test test/models_test.dart` → PASS (3 tests)

- [ ] **Step 5: Commit** — `git add -A && git commit -m "feat: pure-Dart domain models"`

