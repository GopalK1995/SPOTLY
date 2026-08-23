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

