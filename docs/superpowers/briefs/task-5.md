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

## Task 5: Seed data and the Drift-backed repository

**Files:**
- Create: `lib/core/database/seed_data.dart`
- Create: `lib/core/database/drift_animal_repository.dart`
- Test: `test/seed_test.dart`

**Interfaces:**
- Consumes: `AppDatabase`, `AnimalRepository`
- Produces: `Future<void> seedIfEmpty(AppDatabase db)`; `DriftAnimalRepository(AppDatabase db) implements AnimalRepository`

- [ ] **Step 1: Write the failing test**

```dart
// test/seed_test.dart
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/geo_point.dart';

void main() {
  test('seeding creates 8 species and 30 animals, and the repo reads them', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);

    final repo = DriftAnimalRepository(db);
    expect((await repo.allSpecies()).length, 8);

    final near = await repo.nearby(
        centre: const GeoPoint(lat: 12.9716, lng: 77.5946), radiusMetres: 50000);
    expect(near.length, 30);
    await db.close();
  });

  test('seeding twice does not duplicate', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    await seedIfEmpty(db);
    expect((await DriftAnimalRepository(db).allSpecies()).length, 8);
    await db.close();
  });
}
```

- [ ] **Step 2: Run and watch it fail** — FAIL, files missing.

- [ ] **Step 3: Write the seeder**

Seed exactly 8 species and 30 animals scattered within ~5km of `12.9716, 77.5946`. Use a fixed
seed so the data is identical on every run.

```dart
// lib/core/database/seed_data.dart
import 'dart:math';
import 'package:drift/drift.dart';
import 'app_database.dart';

const _species = [
  ('s1', 'Street Dog',   'Mammal', 'common',    'dog'),
  ('s2', 'House Cat',    'Mammal', 'common',    'cat'),
  ('s3', 'House Crow',   'Bird',   'common',    'crow'),
  ('s4', 'Rock Pigeon',  'Bird',   'common',    'pigeon'),
  ('s5', 'Palm Squirrel','Mammal', 'uncommon',  'squirrel'),
  ('s6', 'Garden Lizard','Reptile','uncommon',  'lizard'),
  ('s7', 'Kingfisher',   'Bird',   'rare',      'kingfisher'),
  ('s8', 'Slender Loris','Mammal', 'legendary', 'loris'),
];

const _names = ['Bruno','Mishti','Kalu','Rani','Simba','Coco','Bagheera','Laddu',
  'Moti','Chintu','Pixel','Ash','Nimbu','Toto','Bubbles','Rocky','Zara','Milo',
  'Pepper','Juno','Tara','Oreo','Kiwi','Suzi','Bolt','Maya','Chotu','Nova','Rio','Dusty'];

Future<void> seedIfEmpty(AppDatabase db) async {
  final existing = await db.select(db.speciesTable).get();
  if (existing.isNotEmpty) return;

  await db.batch((b) {
    for (final (id, name, cat, rarity, icon) in _species) {
      b.insert(db.speciesTable, SpeciesTableCompanion.insert(
          id: id, name: name, category: cat, rarity: rarity, icon: icon));
    }
  });

  final rnd = Random(20260823);
  final now = DateTime(2026, 8, 23);
  await db.batch((b) {
    for (var i = 0; i < 30; i++) {
      final sp = _species[rnd.nextInt(_species.length)];
      b.insert(db.animals, AnimalsCompanion.insert(
        id: 'a${i + 1}',
        name: _names[i],
        speciesId: sp.$1,
        primaryPhoto: 'assets/mock/${sp.$5}.jpg',
        createdBy: 'u1',
        approxLat: 12.9716 + (rnd.nextDouble() - 0.5) * 0.09,
        approxLng: 77.5946 + (rnd.nextDouble() - 0.5) * 0.09,
        lastSeenAt: now.subtract(Duration(hours: rnd.nextInt(240))),
        createdAt: now,
        sightingCount: Value(1 + rnd.nextInt(6)),
      ));
    }
  });
}
```

```dart
// lib/core/database/drift_animal_repository.dart
import 'dart:math';
import 'package:drift/drift.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/species.dart';
import 'package:spotly/shared/repositories/animal_repository.dart';
import 'app_database.dart';

class DriftAnimalRepository implements AnimalRepository {
  final AppDatabase _db;
  DriftAnimalRepository(this._db);

  @override
  Future<List<Species>> allSpecies() async {
    final rows = await _db.select(_db.speciesTable).get();
    return rows.map((r) => Species(
      id: r.id, name: r.name, category: r.category, icon: r.icon,
      rarity: RarityTier.values.byName(r.rarity),
    )).toList();
  }

  @override
  Future<Animal?> byId(String id) async {
    final r = await (_db.select(_db.animals)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return r == null ? null : _toModel(r);
  }

  @override
  Future<List<Animal>> nearby({required GeoPoint centre, required double radiusMetres}) async {
    final rows = await _db.select(_db.animals).get();
    return rows
        .map(_toModel)
        .where((a) => _metres(centre, a.approxLocation) <= radiusMetres)
        .toList();
  }

  Animal _toModel(AnimalRow r) => Animal(
        id: r.id, name: r.name, speciesId: r.speciesId,
        approxLocation: GeoPoint(lat: r.approxLat, lng: r.approxLng),
        photoUrl: r.primaryPhoto, sightingCount: r.sightingCount,
        lastSeenAt: r.lastSeenAt,
      );

  static double _metres(GeoPoint a, GeoPoint b) {
    const r = 6371000.0;
    final dLat = (b.lat - a.lat) * pi / 180, dLng = (b.lng - a.lng) * pi / 180;
    final h = sin(dLat / 2) * sin(dLat / 2) +
        cos(a.lat * pi / 180) * cos(b.lat * pi / 180) * sin(dLng / 2) * sin(dLng / 2);
    return 2 * r * asin(sqrt(h));
  }
}
```

Note: the generated row class is named after the table — if `build_runner` names it
`Animal` and clashes with the domain model, import the database with a prefix
(`import 'app_database.dart' as db;`) and use `db.Animal`.

- [ ] **Step 4: Regenerate and run** — `dart run build_runner build --delete-conflicting-outputs` then `flutter test` → PASS

- [ ] **Step 5: Commit** — `git add -A && git commit -m "feat: seed data and Drift-backed AnimalRepository"`

