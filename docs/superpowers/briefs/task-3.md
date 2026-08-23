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

## Task 3: Repository interfaces, fakes, and the architecture test

This task is what makes the architectural rule real rather than aspirational.

**Files:**
- Create: `lib/shared/repositories/animal_repository.dart`
- Create: `test/fakes/fake_animal_repository.dart`
- Test: `test/architecture_test.dart`, `test/animal_repository_test.dart`

**Interfaces:**
- Produces: `abstract interface class AnimalRepository { Future<List<Animal>> nearby({required GeoPoint centre, required double radiusMetres}); Future<Animal?> byId(String id); Future<List<Species>> allSpecies(); }`

- [ ] **Step 1: Write the failing architecture test**

```dart
// test/architecture_test.dart
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no feature file imports an infrastructure or vendor package', () {
    const banned = ['package:drift', 'package:flutter_map', 'package:geolocator',
                    'package:supabase', 'package:sqlite'];
    final offenders = <String>[];

    final dir = Directory('lib/features');
    if (!dir.existsSync()) return;

    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final b in banned) {
        if (src.contains("import '$b") || src.contains('import "$b')) {
          offenders.add('${f.path} imports $b');
        }
      }
    }
    expect(offenders, isEmpty,
        reason: 'Feature code must depend only on models, interfaces and providers.');
  });
}
```

- [ ] **Step 2: Run it** — `flutter test test/architecture_test.dart`
Expected: PASS trivially (no features yet). It becomes a real guard from Task 8 onward. This is intentional — the guard must exist *before* the code it guards.

- [ ] **Step 3: Write the interface and a hand-written fake**

```dart
// lib/shared/repositories/animal_repository.dart
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/species.dart';

abstract interface class AnimalRepository {
  Future<List<Animal>> nearby({required GeoPoint centre, required double radiusMetres});
  Future<Animal?> byId(String id);
  Future<List<Species>> allSpecies();
}
```

```dart
// test/fakes/fake_animal_repository.dart
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/species.dart';
import 'package:spotly/shared/repositories/animal_repository.dart';

class FakeAnimalRepository implements AnimalRepository {
  final List<Animal> animals;
  final List<Species> species;
  FakeAnimalRepository({this.animals = const [], this.species = const []});

  @override
  Future<List<Animal>> nearby({required GeoPoint centre, required double radiusMetres}) async
      => animals;
  @override
  Future<Animal?> byId(String id) async =>
      animals.where((a) => a.id == id).firstOrNull;
  @override
  Future<List<Species>> allSpecies() async => species;
}
```

- [ ] **Step 4: Write and run the repository contract test**

```dart
// test/animal_repository_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'fakes/fake_animal_repository.dart';

void main() {
  final bruno = Animal(id: 'a1', name: 'Bruno', speciesId: 's1',
      approxLocation: const GeoPoint(lat: 12.9, lng: 77.6),
      photoUrl: 'x', sightingCount: 1, lastSeenAt: DateTime(2026));

  test('byId returns the animal when present', () async {
    final repo = FakeAnimalRepository(animals: [bruno]);
    expect((await repo.byId('a1'))?.name, 'Bruno');
  });

  test('byId returns null when absent', () async {
    final repo = FakeAnimalRepository(animals: [bruno]);
    expect(await repo.byId('nope'), isNull);
  });
}
```

Run: `flutter test` → Expected: PASS. If `firstOrNull` errors, add `import 'package:collection/collection.dart';` to the fake.

- [ ] **Step 5: Commit** — `git add -A && git commit -m "feat: repository interface, fake, and architecture guard test"`

