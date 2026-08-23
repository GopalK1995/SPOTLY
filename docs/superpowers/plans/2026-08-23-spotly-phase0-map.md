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

## File Structure

| Path | Responsibility |
|---|---|
| `lib/core/theme/app_theme.dart` | ThemeData, colour scheme, text theme |
| `lib/core/theme/app_colors.dart` | Raw palette + rarity tier colours |
| `lib/core/database/app_database.dart` | Drift database, 11 tables |
| `lib/core/database/seed_data.dart` | Species + mock animal seeding |
| `lib/core/location/location_service.dart` | `LocationService` interface |
| `lib/core/location/geolocator_location_service.dart` | geolocator implementation |
| `lib/core/maps/tile_provider.dart` | `SpotlyTileProvider` interface |
| `lib/core/maps/protomaps_tile_provider.dart` | Protomaps implementation |
| `lib/shared/models/*.dart` | Pure-Dart domain models |
| `lib/features/explore/**` | Map screen, markers, detail sheet |
| `lib/navigation/app_router.dart` | go_router config + shell |
| `test/architecture_test.dart` | Enforces the import rule |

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

---

## Task 4: Drift database with 11 tables

**Files:**
- Create: `lib/core/database/app_database.dart`
- Test: `test/database_test.dart`

**Interfaces:**
- Produces: `AppDatabase` with generated DAOs; tables `Users`, `Animals`, `Sightings`, `SpeciesTable`, `AnimalCharacteristics`, `Badges`, `UserBadges`, `Friends`, `Reports`, `PendingUploads`, `SyncState`

- [ ] **Step 1: Write the failing test**

```dart
// test/database_test.dart
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';

void main() {
  test('database opens with all 11 tables', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    expect(db.allTables.length, 11);
    await db.close();
  });
}
```

- [ ] **Step 2: Run and watch it fail** — FAIL, `app_database.dart` missing.

- [ ] **Step 3: Define the tables**

```dart
// lib/core/database/app_database.dart
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class Users extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  TextColumn get profilePhoto => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override Set<Column> get primaryKey => {id};
}

class SpeciesTable extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get category => text()();
  TextColumn get rarity => text()();
  TextColumn get icon => text()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  @override Set<Column> get primaryKey => {id};
}

class Animals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get speciesId => text()();
  TextColumn get description => text().nullable()();
  TextColumn get primaryPhoto => text()();
  TextColumn get createdBy => text()();
  RealColumn get approxLat => real()();
  RealColumn get approxLng => real()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get sightingCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastSeenAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  @override Set<Column> get primaryKey => {id};
}

class Sightings extends Table {
  TextColumn get id => text()();
  TextColumn get animalId => text()();
  TextColumn get userId => text()();
  TextColumn get photo => text().nullable()();
  RealColumn get lat => real()();
  RealColumn get lng => real()();
  TextColumn get healthObservation => text().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get observedAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  @override Set<Column> get primaryKey => {id};
}

class AnimalCharacteristics extends Table {
  TextColumn get id => text()();
  TextColumn get animalId => text()();
  TextColumn get type => text()();
  TextColumn get value => text()();
  TextColumn get createdBy => text()();
  @override Set<Column> get primaryKey => {id};
}

class Badges extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text()();
  TextColumn get icon => text()();
  TextColumn get criteria => text()();
  @override Set<Column> get primaryKey => {id};
}

class UserBadges extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get badgeId => text()();
  DateTimeColumn get earnedAt => dateTime()();
  @override Set<Column> get primaryKey => {id};
}

class Friends extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get friendUserId => text()();
  TextColumn get status => text()();
  DateTimeColumn get createdAt => dateTime()();
  @override Set<Column> get primaryKey => {id};
}

class Reports extends Table {
  TextColumn get id => text()();
  TextColumn get reporterId => text()();
  TextColumn get targetType => text()();
  TextColumn get targetId => text()();
  TextColumn get reason => text()();
  TextColumn get status => text()();
  DateTimeColumn get createdAt => dateTime()();
  @override Set<Column> get primaryKey => {id};
}

class PendingUploads extends Table {
  TextColumn get id => text()();
  TextColumn get payloadType => text()();
  TextColumn get payloadJson => text()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  @override Set<Column> get primaryKey => {id};
}

class SyncState extends Table {
  TextColumn get entity => text()();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();
  @override Set<Column> get primaryKey => {entity};
}

@DriftDatabase(tables: [Users, SpeciesTable, Animals, Sightings, AnimalCharacteristics,
    Badges, UserBadges, Friends, Reports, PendingUploads, SyncState])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'spotly'));
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 1;
}
```

- [ ] **Step 4: Generate the Drift code**

```powershell
dart run build_runner build --delete-conflicting-outputs
```

- [ ] **Step 5: Run and watch pass** — `flutter test test/database_test.dart` → PASS

- [ ] **Step 6: Commit** — `git add -A && git commit -m "feat: Drift database with 11 tables"`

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

---

## Task 6: LocationService behind an interface

**Files:**
- Create: `lib/core/location/location_service.dart`, `lib/core/location/geolocator_location_service.dart`
- Create: `test/fakes/fake_location_service.dart`
- Test: `test/location_test.dart`

**Interfaces:**
- Produces: `abstract interface class LocationService { Future<bool> ensurePermission(); Future<GeoPoint?> current(); }`

- [ ] **Step 1: Write the failing test**

```dart
// test/location_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'fakes/fake_location_service.dart';

void main() {
  test('returns null when permission is denied', () async {
    final svc = FakeLocationService(granted: false);
    expect(await svc.ensurePermission(), isFalse);
    expect(await svc.current(), isNull);
  });

  test('returns a position when granted', () async {
    final svc = FakeLocationService(
        granted: true, position: const GeoPoint(lat: 12.9716, lng: 77.5946));
    expect(await svc.current(), const GeoPoint(lat: 12.9716, lng: 77.5946));
  });
}
```

- [ ] **Step 2: Run and watch it fail.**

- [ ] **Step 3: Write interface, fake, and real implementation**

```dart
// lib/core/location/location_service.dart
import 'package:spotly/shared/models/geo_point.dart';

abstract interface class LocationService {
  Future<bool> ensurePermission();
  Future<GeoPoint?> current();
}
```

```dart
// test/fakes/fake_location_service.dart
import 'package:spotly/core/location/location_service.dart';
import 'package:spotly/shared/models/geo_point.dart';

class FakeLocationService implements LocationService {
  final bool granted;
  final GeoPoint? position;
  FakeLocationService({required this.granted, this.position});

  @override
  Future<bool> ensurePermission() async => granted;
  @override
  Future<GeoPoint?> current() async => granted ? position : null;
}
```

```dart
// lib/core/location/geolocator_location_service.dart
import 'package:geolocator/geolocator.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'location_service.dart';

class GeolocatorLocationService implements LocationService {
  @override
  Future<bool> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    return p == LocationPermission.always || p == LocationPermission.whileInUse;
  }

  @override
  Future<GeoPoint?> current() async {
    if (!await ensurePermission()) return null;
    final pos = await Geolocator.getCurrentPosition();
    return GeoPoint(lat: pos.latitude, lng: pos.longitude);
  }
}
```

- [ ] **Step 4: Add the Android permissions**

In `android/app/src/main/AndroidManifest.xml`, inside `<manifest>` above `<application>`:

```xml
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
<uses-permission android:name="android.permission.INTERNET"/>
```

- [ ] **Step 5: Run and watch pass** — `flutter test test/location_test.dart` → PASS

- [ ] **Step 6: Commit** — `git add -A && git commit -m "feat: LocationService interface with geolocator implementation"`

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

---

## Self-review

**Spec coverage.** Every Section 3 deliverable maps to a task: theme→T1, models→T2, interfaces+rule→T3, Drift 11 tables→T4, seed→T5, location→T6, tiles→T7, shell/nav→T8, map/markers/clustering/sheet→T9. DoD #7 (import rule) is enforced by the test written in T3 and re-verified in T8 and T9.

**Placeholder scan.** Tasks 8 Step 3 and 9 Steps 3/5 describe widget composition in prose rather than full code, because the code is long and mechanical. Every type, provider name and parameter they use is defined explicitly above. This is a deliberate, flagged exception to the no-placeholders rule — flag it to the executor rather than pretending otherwise.

**Type consistency.** `AnimalRepository` methods (`nearby`, `byId`, `allSpecies`) are identical across T3, T5 and T9. `GeoPoint(lat:, lng:)` is consistent throughout. `RarityTier` is defined once in T1 and reused. `AppColors.rarity()` is defined in T1 and consumed in T9.

**Known risk.** Drift generates a row class named after the table; `Animals` → `Animal` will collide with the domain model of the same name. T5 Step 3 calls this out and prescribes a prefixed import. If it bites, the alternative is renaming the domain model to `AnimalModel`.
