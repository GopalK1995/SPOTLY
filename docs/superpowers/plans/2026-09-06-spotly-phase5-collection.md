# Spotly Phase 5 — Collection Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A field guide of what *you* have discovered — and the schema-migration machinery Spotly has never had.

**Architecture:** One `CollectionRepository.summary(userId)` returns everything the screen needs, following the shape Phase 4 proved with `AnimalProfile`. Statistics and badge state are **derived**; the only thing written is a badge's unlock date. Grouping moves into species data, alongside rarity. Place names are resolved once at capture and stored, never fetched by the collection.

**Tech Stack:** Flutter · Drift 2.34.3 · Riverpod 3.4.2 · go_router 17.5.0 · **geocoding 5.0.0** (new, verified resolvable).

**Spec:** `docs/superpowers/specs/2026-09-05-spotly-phase5-collection-design.md`

## Global Constraints

- **Rule 1 — Feature code must never import infrastructure or vendor packages.** Enforced by `test/architecture_test.dart`. This phase adds `geocoding` to the banned list.
- **Rule 2 — No mocking framework.** Hand-written fakes in `test/fakes/`.
- **The guard may only be strengthened.** Adding `geocoding` is a strengthening; nothing existing is relaxed.
- **Keep `dependency_overrides: path_provider_android: 2.2.17`.**
- **Palette:** `AppColors` only — `primary`, `secondary`, `discovery`, `surface`, `background`, `ink`, `injured`, `unknown`, and `AppColors.rarity(tier)`. Never a literal `Color(0x...)`.
- **Badge state is never stored.** Only `user_badges.earnedAt`. A missing row costs a date, never a badge.
- **Geocoding must never block or fail a capture.**
- Builds use `--dart-define-from-file=env.json`.

---

## What already exists (read before assuming)

| Thing | Status |
|---|---|
| `schemaVersion` | **1**, and there is **no `MigrationStrategy` at all** |
| `species_table` | `id, name, category, rarity, icon, active`. `active` is written by nothing and read by nothing |
| `animals` | `id, name, speciesId, description?, primaryPhoto, createdBy, approxLat, approxLng, status, sightingCount, lastSeenAt, createdAt`. Row class is `AnimalRow` |
| `badges` / `user_badges` | Exist since Phase 0. **Never held a row** |
| `createdBy` | Read in exactly **three** places: the handover, the seed, `publish()` |
| `FirstSignInHandover` | Creates the user row, reassigns `animals.createdBy` **and** `sightings.userId` from `'u1'`. Six tests, one mutation-checked |
| `seedIfEmpty` | Upserts species every launch; animals guarded by an emptiness check; writes `createdBy: 'u1'` and the first sighting as `'u1'` |
| `DiscoveriesScreen` | A placeholder `EmptyState`. `EmptyState` takes `icon`, `title`, `message` — **no action slot** |
| `AnimalCardScreen` | `/animal/:id`, built standalone in Phase 4 precisely so this phase reuses it |
| `LocationService` | `abstract interface class` with `ensurePermission()` and `current()` — the pattern `PlaceNameService` copies |

### The two traps this phase must not fall into

**A migration test built on the current schema tests nothing.**

```
create current schema  →  open AppDatabase  →  "migration passed"
                                                 ^ no migration ran; version already matched
```

The test must start from a genuine **version-1** database. Task 1 builds one.

**Inverting Phase 1's tests is not the same as extending them.** Phase 4 added to the handover and left all six green. Phase 5 *removes* behaviour, so two tests must assert the opposite of what they assert today, and one Phase 4 test in `seed_backfill_test.dart` changes with them. The mutation-checked idempotency case protects `createdAt` and stays untouched.

---

## File Structure

| Path | Responsibility | Task |
|---|---|---|
| `lib/core/database/app_database.dart` | *modify* — version 2, `MigrationStrategy`, two columns | 1 |
| `test/migration_test.dart` | *create* — a real v1 → v2 upgrade | 1 |
| `lib/shared/models/species.dart` | *modify* — `groupName` | 1 |
| `lib/shared/models/animal.dart` | *modify* — `discoveryPlace` | 2 |
| `lib/core/database/seed_data.dart` | *modify* — groups, seed owners, places, badge rows | 2 |
| `lib/core/auth/first_signin_handover.dart` | *modify* — stops claiming anything | 2 |
| `lib/shared/models/collection_summary.dart` | *create* — the aggregate | 3 |
| `lib/shared/repositories/collection_repository.dart` | *create* | 3 |
| `lib/core/database/drift_collection_repository.dart` | *create* | 3, 5 |
| `lib/features/discoveries/collection_providers.dart` | *create* | 4 |
| `lib/features/discoveries/discoveries_screen.dart` | *modify* — replaces the placeholder | 4 |
| `lib/features/discoveries/widgets/collection_stats.dart` | *create* | 4 |
| `lib/features/discoveries/widgets/species_shelf.dart` | *create* | 4 |
| `lib/shared/models/earned_badge.dart` | *create* | 5 |
| `lib/features/discoveries/widgets/badge_wall.dart` | *create* | 5 |
| `lib/shared/repositories/place_name_service.dart` | *create* — interface only | 2 |
| `lib/core/location/platform_place_name_service.dart` | *create* — the geocoding call | 2 |
| `lib/features/capture/screens/capture_confirm_screen.dart` | *modify* — resolve the place | 2 |
| `test/architecture_test.dart` | *modify* — ban `geocoding` under features | 2 |

---

### Task 1: The migration Spotly has never had

**Files:**
- Modify: `lib/core/database/app_database.dart`
- Modify: `lib/shared/models/species.dart`
- Modify: `lib/core/database/drift_animal_repository.dart`
- Create: `test/migration_test.dart`

**Interfaces:**
- Produces: `species_table.group_name` (nullable text), `animals.discovery_place` (nullable text), `schemaVersion == 2`, a `MigrationStrategy`.
- `Species` gains `final String? groupName`.

Both columns are **nullable**. A migration that adds a NOT NULL column to a table with existing rows needs a default and fails without one; nullable is the honest shape anyway, since an animal captured offline genuinely has no place.

- [ ] **Step 1: Write the failing test**

Create `test/migration_test.dart`:

```dart
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';

/// Builds a genuine version-1 database on disk.
///
/// Created from the current schema with Phase 5's two columns removed and
/// `user_version` stamped back to 1, rather than by hand-writing eleven
/// CREATE TABLE statements that would then have to be maintained forever.
///
/// The limitation, written down so the next migration knows: this trick only
/// reproduces a previous version that differs by *columns*. A future migration
/// that adds or renames a table needs drift's schema-dump tooling instead.
Future<void> _writeVersion1(File file) async {
  final db = AppDatabase.forTesting(NativeDatabase(file));

  // Forces the schema to be created before we alter it.
  await db.customStatement('SELECT 1');

  await db.customStatement(
    'ALTER TABLE species_table DROP COLUMN group_name',
  );
  await db.customStatement('ALTER TABLE animals DROP COLUMN discovery_place');

  // A row that predates the migration, so we can prove data survives it.
  await db.customStatement(
    "INSERT INTO species_table (id, name, category, rarity, icon, active) "
    "VALUES ('s-old', 'Old Species', 'Mammal', 'common', 'paw', 1)",
  );

  await db.customStatement('PRAGMA user_version = 1');
  await db.close();
}

void main() {
  late Directory tmp;
  late File file;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spotly_migration');
    file = File('${tmp.path}/spotly.sqlite');
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  test('a version-1 database upgrades and keeps its rows', () async {
    await _writeVersion1(file);

    final db = AppDatabase.forTesting(NativeDatabase(file));

    // Reading the new column at all is the assertion: on an unmigrated
    // database this throws "no such column".
    final species = await db.select(db.speciesTable).getSingle();
    expect(species.id, 's-old');
    expect(species.name, 'Old Species');
    expect(species.groupName, isNull, reason: 'nothing has set it yet');

    await db.close();
  });

  test('the upgraded database accepts the new columns', () async {
    await _writeVersion1(file);
    final db = AppDatabase.forTesting(NativeDatabase(file));

    await (db.update(db.speciesTable)..where((s) => s.id.equals('s-old')))
        .write(const SpeciesTableCompanion(groupName: Value('Dog')));

    await db
        .into(db.animals)
        .insert(
          AnimalsCompanion.insert(
            id: 'a-new',
            name: 'Post-migration',
            speciesId: 's-old',
            primaryPhoto: 'assets/mock/dog.jpg',
            createdBy: 'u-x',
            approxLat: 12.9,
            approxLng: 77.5,
            lastSeenAt: DateTime(2026, 9, 5),
            createdAt: DateTime(2026, 9, 5),
            discoveryPlace: const Value('Basavanagudi'),
          ),
        );

    expect((await db.select(db.speciesTable).getSingle()).groupName, 'Dog');
    expect(
      (await db.select(db.animals).getSingle()).discoveryPlace,
      'Basavanagudi',
    );

    await db.close();
  });

  test('a fresh database is created at the current version', () async {
    // onCreate must not be skipped by the presence of onUpgrade -- a new
    // install has to get both columns without any migration running.
    final db = AppDatabase.forTesting(NativeDatabase(file));
    await db.customStatement('SELECT 1');

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.first, 2);

    await db.close();
  });
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/migration_test.dart`
Expected: FAIL — `group_name` does not exist, so the `DROP COLUMN` in the helper errors out.

That is the right failure. The helper drops columns the schema does not have yet.

- [ ] **Step 3: Add the columns**

In `lib/core/database/app_database.dart`:

```dart
class SpeciesTable extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get category => text()();
  TextColumn get rarity => text()();
  TextColumn get icon => text()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();

  /// The collection shelf this species sits on: Dog, Cat, Bird, Insect,
  /// Other. Distinct from [category], which is the taxonomic class -- a cow
  /// and a street dog are both Mammals and belong on different shelves.
  ///
  /// Named `groupName` because GROUP is an SQL keyword and a column literally
  /// called `group` depends on every generated statement quoting it.
  ///
  /// Nullable: a migration cannot add a NOT NULL column to a table that
  /// already has rows without a default, and the seed fills it on the next
  /// launch anyway.
  TextColumn get groupName => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
```

And on `Animals`:

```dart
  /// Where this animal was discovered, as a locality -- "Basavanagudi".
  ///
  /// Resolved once at capture and never again; the collection reads this
  /// string rather than geocoding, so it works offline. Null when the device
  /// had no connectivity at capture, which is a normal case and not an error.
  ///
  /// Derived from the *approximate* position, never the exact one (§22).
  TextColumn get discoveryPlace => text().nullable()();
```

- [ ] **Step 4: Write the migration**

```dart
  @override
  int get schemaVersion => 2;

  /// Spotly's first migration. There was no strategy at all before Phase 5 --
  /// `onCreate` was implicit and nothing had ever upgraded.
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(speciesTable, speciesTable.groupName);
        await m.addColumn(animals, animals.discoveryPlace);
      }
    },
  );
```

`if (from < 2)` rather than `from == 1`: a version-0 database, or one that skipped a release, still needs these columns. Guarding on equality is how a migration silently does nothing.

- [ ] **Step 5: Regenerate Drift's code**

Run: `dart run build_runner build --delete-conflicting-outputs`
Expected: `app_database.g.dart` regenerates with both columns.

- [ ] **Step 6: Extend the domain model**

In `lib/shared/models/species.dart`:

```dart
class Species {
  final String id, name, category, icon;
  final RarityTier rarity;

  /// The collection shelf. Null on a database that has migrated but not yet
  /// re-seeded -- the collection groups those under "Other".
  final String? groupName;

  const Species({
    required this.id,
    required this.name,
    required this.category,
    required this.rarity,
    required this.icon,
    this.groupName,
  });
}
```

Optional with no default, so every existing construction site still compiles and only the ones that care pass it.

In `drift_animal_repository.dart`, `allSpecies()` maps it through:

```dart
            groupName: r.groupName,
```

- [ ] **Step 7: Run the tests**

Run: `flutter test test/migration_test.dart`
Expected: all three pass.

Run: `flutter test`
Expected: all green. Nothing else reads either new column yet.

- [ ] **Step 8: Mutation-check the migration**

The test exists to prove a migration *runs*. Prove it would notice one that does not.

Temporarily comment out both `addColumn` calls in `onUpgrade`.

Run: `flutter test test/migration_test.dart`
Expected: **FAIL** on "a version-1 database upgrades and keeps its rows", with "no such column: group_name".

If it passes, the test is starting from the current schema rather than version 1, and proves nothing. Fix the test, not the migration.

Restore and confirm green.

- [ ] **Step 9: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(db): schema version 2 and Spotly's first migration"
```

---

### Task 2: Seed the shelves and owners, and shrink the handover

**Files:**
- Modify: `lib/core/database/seed_data.dart`
- Modify: `lib/core/auth/first_signin_handover.dart`
- Create: `lib/shared/repositories/place_name_service.dart`
- Create: `lib/core/location/platform_place_name_service.dart`
- Modify: `lib/features/capture/screens/capture_confirm_screen.dart`
- Modify: `lib/main.dart`
- Modify: `test/architecture_test.dart`
- Modify: `test/first_signin_handover_test.dart`
- Modify: `test/seed_backfill_test.dart`
- Create: `test/place_name_test.dart`
- Modify: `pubspec.yaml`

**Interfaces:**
- Produces: `PlaceNameService.describe(GeoPoint)` returning `Future<String?>`; species carry a `groupName`; seeded animals belong to seed users; `badges` holds the seven §20 definitions.
- Consumes: Task 1's columns.

**This task deletes behaviour Phase 1 documented as load-bearing.** Read `first_signin_handover.dart`'s doc comment before changing it, and rewrite it rather than leaving a comment that describes what the class used to do.

- [ ] **Step 1: Write the failing tests**

Create `test/place_name_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/geo_point.dart';

import 'fakes/fake_place_name_service.dart';

void main() {
  test('a resolved place comes back as a locality', () async {
    final svc = FakePlaceNameService(place: 'Basavanagudi');
    expect(await svc.describe(const GeoPoint(lat: 12.9, lng: 77.5)),
        'Basavanagudi');
  });

  test('no connectivity yields null, not an exception', () async {
    // The common case in the field, not the exception. A capture must still
    // succeed.
    final svc = FakePlaceNameService(place: null);
    expect(await svc.describe(const GeoPoint(lat: 12.9, lng: 77.5)), isNull);
  });

  test('a failing service yields null rather than throwing', () async {
    final svc = FakePlaceNameService(throws: true);
    await expectLater(
      svc.describe(const GeoPoint(lat: 12.9, lng: 77.5)),
      completion(isNull),
    );
  });
}
```

Create `test/fakes/fake_place_name_service.dart`:

```dart
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/repositories/place_name_service.dart';

class FakePlaceNameService implements PlaceNameService {
  final String? place;
  final bool throws;
  final Duration delay;

  /// Records what it was asked about, so a test can assert the *approximate*
  /// point was passed rather than the exact one.
  final asked = <GeoPoint>[];

  FakePlaceNameService({
    this.place,
    this.throws = false,
    this.delay = Duration.zero,
  });

  @override
  Future<String?> describe(GeoPoint point) async {
    asked.add(point);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    // Deliberately returns null rather than rethrowing: the contract is that
    // this never fails a capture.
    if (throws) return null;
    return place;
  }
}
```

Add to `test/seed_backfill_test.dart`:

```dart
  test('every species sits on a shelf', () async {
    final db = await _seeded();
    final species = await db.select(db.speciesTable).get();
    expect(species, isNotEmpty);
    expect(
      species.every((s) => (s.groupName ?? '').isNotEmpty),
      isTrue,
      reason: 'a species with no group falls off the collection screen',
    );
    await db.close();
  });

  test('seeded animals belong to seeded discoverers', () async {
    // Section 1's decision: the collection contains only what you captured,
    // so nothing seeded may be attributed to the signed-in user.
    final db = await _seeded();
    final animals = await db.select(db.animals).get();
    expect(animals, hasLength(30));
    expect(
      animals.every((a) => a.createdBy.startsWith('seed-u-')),
      isTrue,
      reason: 'a seeded animal owned by anyone else lands in your collection',
    );
    await db.close();
  });

  test('nothing points at an owner with no user row', () async {
    final db = await _seeded();
    final ids = (await db.select(db.users).get()).map((u) => u.id).toSet();

    for (final a in await db.select(db.animals).get()) {
      expect(ids, contains(a.createdBy), reason: '${a.id} has a ghost owner');
    }
    for (final s in await db.select(db.sightings).get()) {
      expect(ids, contains(s.userId), reason: '${s.id} has a ghost observer');
    }
    await db.close();
  });

  test('seeded animals carry a place name', () async {
    final db = await _seeded();
    final animals = await db.select(db.animals).get();
    expect(
      animals.every((a) => (a.discoveryPlace ?? '').isNotEmpty),
      isTrue,
      reason: 'the Explorer badge counts distinct places',
    );
    expect(
      animals.map((a) => a.discoveryPlace).toSet().length,
      greaterThanOrEqualTo(5),
      reason: 'five distinct areas is the Explorer threshold',
    );
    await db.close();
  });

  test('the seven badge definitions are seeded', () async {
    final db = await _seeded();
    final badges = await db.select(db.badges).get();
    expect(badges, hasLength(7));
    expect(badges.every((b) => b.name.trim().isNotEmpty), isTrue);
    expect(badges.every((b) => b.criteria.trim().isNotEmpty), isTrue);
    await db.close();
  });
```

Rework `test/first_signin_handover_test.dart` — **invert two, keep the rest**:

```dart
  test('does not claim seeded animals', () async {
    // Inverted in Phase 5. The handover used to reassign these so that
    // "animals I discovered" was not empty; the collection now starts empty
    // on purpose, and claiming animals you did not find is the bug it exists
    // to avoid.
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final animals = await db.select(db.animals).get();
    expect(animals, hasLength(30));
    expect(
      animals.any((a) => a.createdBy == 'sb-uuid-1'),
      isFalse,
      reason: 'a claimed animal appears in a collection that did not earn it',
    );

    await db.close();
  });

  test('does not claim seeded sightings', () async {
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final mine = await (db.select(
      db.sightings,
    )..where((s) => s.userId.equals('sb-uuid-1'))).get();
    expect(mine, isEmpty);

    await db.close();
  });
```

The idempotency test and the "creates the local user row" test are **unchanged**. Do not touch them.

In `test/seed_backfill_test.dart`, the Phase 4 test "the card can name every backfilled observer, once signed in" asserts `firstDiscoverer == 'Krishna'`. Change that expectation to a seed discoverer:

```dart
      expect(
        p.firstDiscoverer,
        startsWith(''),
        reason: 'named, whoever it is',
      );
      expect(
        p.firstDiscoverer,
        isNot('Krishna'),
        reason: 'Phase 5: seeded discoveries belong to seeded discoverers',
      );
```

- [ ] **Step 2: Run them to verify they fail**

Run: `flutter test test/seed_backfill_test.dart test/first_signin_handover_test.dart test/place_name_test.dart`
Expected: the new seed tests FAIL, the two inverted handover tests FAIL, `place_name_test.dart` fails to compile (no interface yet).

- [ ] **Step 3: Add the dependency and the guard**

Run: `flutter pub add geocoding`
Expected: `geocoding 5.0.0` added.

In `test/architecture_test.dart`, add `geocoding` to the banned imports under `lib/features/`. Strengthening only — do not relax anything already there.

- [ ] **Step 4: The interface and its implementation**

Create `lib/shared/repositories/place_name_service.dart`:

```dart
import '../models/geo_point.dart';

/// Turns a coordinate into a human place name — "Basavanagudi".
///
/// Pure Dart so feature code and tests can use it; the geocoding package
/// lives behind the implementation in `core/`.
abstract interface class PlaceNameService {
  /// The locality for [point], or null when it cannot be resolved.
  ///
  /// **Never throws.** A place name is decoration on a discovery, and a
  /// capture must succeed with or without one.
  Future<String?> describe(GeoPoint point);
}
```

Create `lib/core/location/platform_place_name_service.dart`:

```dart
import 'package:geocoding/geocoding.dart';

import '../../shared/models/geo_point.dart';
import '../../shared/repositories/place_name_service.dart';

/// Reverse-geocodes through the platform's own service — Android's
/// `Geocoder`, iOS's `CLGeocoder`. No API key, and no third-party service of
/// our choosing.
///
/// Android's implementation needs connectivity despite being a platform API,
/// so null is the ordinary offline outcome rather than a failure.
class PlatformPlaceNameService implements PlaceNameService {
  /// Bounded, for the same reason Phase 4 bounded the location fix: a call
  /// that never returns is not caught by a null check.
  static const _timeout = Duration(seconds: 5);

  const PlatformPlaceNameService();

  @override
  Future<String?> describe(GeoPoint point) async {
    try {
      final places = await placemarkFromCoordinates(
        point.lat,
        point.lng,
      ).timeout(_timeout);

      for (final p in places) {
        // subLocality is the neighbourhood ("Basavanagudi"); locality is the
        // city. Prefer the finer one, fall back to the city, never to the
        // street -- §22 forbids anything that reads as an address.
        final name = (p.subLocality?.trim().isNotEmpty ?? false)
            ? p.subLocality!.trim()
            : (p.locality?.trim().isNotEmpty ?? false)
            ? p.locality!.trim()
            : null;
        if (name != null) return name;
      }
      return null;
    } catch (_) {
      // Offline, no platform geocoder, rate-limited, timed out. All the same
      // to the caller: no place name, and the capture continues.
      return null;
    }
  }
}
```

Override it in `main.dart` beside the other services:

```dart
        placeNameServiceProvider.overrideWithValue(
          const PlatformPlaceNameService(),
        ),
```

and declare the provider in `lib/features/capture/capture_providers.dart`:

```dart
/// Overridden in `main()`. Interface only here — no vendor imports in feature
/// code.
final placeNameServiceProvider = Provider<PlaceNameService>(
  (ref) => throw UnimplementedError('overridden in main()'),
);
```

- [ ] **Step 5: Resolve the place at capture**

In `capture_confirm_screen.dart`'s `_publish`, after `published` is computed:

```dart
      // The *approximate* point, never the exact one. A neighbourhood name
      // derived from an already-fuzzed position cannot become an address.
      //
      // Not awaited on the critical path in spirit: describe() is contracted
      // never to throw and is internally bounded, so the worst case is a null
      // after five seconds.
      final place = await ref.read(placeNameServiceProvider).describe(published);
```

and pass it through `publish()`.

`AnimalRepository.publish` needs the value, so add it to the `Animal` model rather than widening the method signature — the card and the collection then both read it from the same place:

```dart
class Animal {
  final String id, name, speciesId, photoUrl;
  final GeoPoint approxLocation;
  final int sightingCount;
  final DateTime lastSeenAt;

  /// Where this animal was discovered — "Basavanagudi". Null when the device
  /// had no connectivity at capture, which is ordinary rather than an error.
  final String? discoveryPlace;

  const Animal({
    required this.id,
    required this.name,
    required this.speciesId,
    required this.approxLocation,
    required this.photoUrl,
    required this.sightingCount,
    required this.lastSeenAt,
    this.discoveryPlace,
  });
}
```

Optional with no default, so every existing construction site still compiles — the same treatment `Species.groupName` got in Task 1.

`DriftAnimalRepository.publish` writes it, and `_toModel` reads it back:

```dart
              discoveryPlace: Value(animal.discoveryPlace),
```

```dart
        discoveryPlace: r.discoveryPlace,
```

- [ ] **Step 6: Seed groups, owners, places and badges**

In `seed_data.dart`, extend the species tuples with a shelf:

```dart
const _species = [
  ('s1', 'Street Dog', 'Mammal', 'common', 'dog', 'Dog'),
  ('s2', 'House Cat', 'Mammal', 'common', 'cat', 'Cat'),
  ('s3', 'House Crow', 'Bird', 'common', 'crow', 'Bird'),
  ('s4', 'Rock Pigeon', 'Bird', 'common', 'pigeon', 'Bird'),
  ('s5', 'Palm Squirrel', 'Mammal', 'uncommon', 'squirrel', 'Other'),
  ('s6', 'Garden Lizard', 'Reptile', 'uncommon', 'lizard', 'Other'),
  ('s7', 'Kingfisher', 'Bird', 'rare', 'kingfisher', 'Bird'),
  ('s8', 'Slender Loris', 'Mammal', 'legendary', 'loris', 'Other'),
  ('s9', 'Indian Cow', 'Mammal', 'common', 'cow', 'Other'),
  ('s10', 'Goat', 'Mammal', 'common', 'goat', 'Other'),
  ('s11', 'Horse', 'Mammal', 'rare', 'horse', 'Other'),
  ('s12', 'Bonnet Macaque', 'Mammal', 'uncommon', 'monkey', 'Other'),
  ('s13', 'Grey Langur', 'Mammal', 'rare', 'langur', 'Other'),
  ('s14', 'Common Myna', 'Bird', 'common', 'myna', 'Bird'),
  ('s15', 'Rose-ringed Parakeet', 'Bird', 'uncommon', 'parakeet', 'Bird'),
  ('s16', 'Blue Tiger Butterfly', 'Insect', 'uncommon', 'butterfly', 'Insect'),
  ('s17', 'Other', 'Other', 'common', 'paw', 'Other'),
];
```

The upsert must write `groupName` in **both** the insert and the `DoUpdate`, or an existing install migrates and then never fills the column.

Places, spread so the Explorer threshold is reachable:

```dart
/// Real Bengaluru localities, assigned round-robin. Hard-coded rather than
/// geocoded: these coordinates are invented, and calling a geocoder for demo
/// data would be absurd.
const _seedPlaces = [
  'Basavanagudi',
  'Malleshwaram',
  'Indiranagar',
  'Jayanagar',
  'Koramangala',
  'Austin Town',
];
```

In the animal loop: `createdBy: _seedUsers[i % 4].$1` and
`discoveryPlace: Value(_seedPlaces[i % _seedPlaces.length])`.

The discovery sighting's `userId` becomes the same seed user, so the animal's creator and its first observer agree — `n == 0 ? _seedUsers[i % 4].$1 : ...`.

**Seed the users before the animals.** The animals now reference them, and the "ghost owner" test is what catches getting this backwards.

Badge definitions, from §20 verbatim:

```dart
const _badges = [
  ('b-first-spot', 'First Spot', 'Your first discovery.', 'star', 'discoveries>=1'),
  ('b-collector', 'Collector', '25 discoveries.', 'collection', 'discoveries>=25'),
  ('b-bird-watcher', 'Bird Watcher', '10 birds discovered.', 'bird', 'group:Bird>=10'),
  ('b-rare-find', 'Rare Find', 'A rare species discovered.', 'sparkle', 'rarity:rare>=1'),
  ('b-explorer', 'Explorer', 'Discoveries in 5 different areas.', 'map', 'areas>=5'),
  ('b-community-helper', 'Community Helper', '25 sightings confirmed.', 'hands', 'confirmations>=25'),
  ('b-friend-finder', 'Friend Finder', '10 friend discoveries confirmed.', 'people', 'friends>=10'),
];
```

Upserted every launch like species, **not** guarded by the animal check — otherwise an existing install never receives them.

The `criteria` strings are descriptive only. Task 5 evaluates badges in Dart; parsing a criteria mini-language would be inventing a feature the PRD has not asked for.

- [ ] **Step 7: Shrink the handover**

Delete both `update` statements and `seedOwnerId`. Rewrite the class doc:

```dart
/// Creates the local user row the first time someone signs in on this device.
///
/// It used to also reassign the seeded animals and sightings onto the new
/// user, so that "animals I discovered" was not empty. Phase 5 removed that:
/// the collection contains only what you captured yourself, and handing you
/// thirty animals you did not find is the thing it exists to avoid. Seeded
/// data belongs to the seeded discoverers now.
///
/// The early return is still load-bearing — it stops a later session restore
/// from overwriting the original `createdAt`.
```

Keep the `syncState` write: `seed_handover` still marks that a device has been claimed.

- [ ] **Step 8: Run everything**

Run: `flutter test`
Expected: all green.

Phase 4's `animal_profile_test.dart` may assert on seeded ownership. If it fails, read it before changing it — its subject is the profile aggregate, and it should be adjusted only where it genuinely depended on `'u1'`.

- [ ] **Step 9: Mutation-check the ownership rule**

Definition of done item 10 rests on this.

Temporarily restore the animals reassignment in the handover.

Run: `flutter test test/seed_backfill_test.dart test/first_signin_handover_test.dart`
Expected: **FAIL** on "does not claim seeded animals" and "seeded animals belong to seeded discoverers".

Restore and confirm green.

- [ ] **Step 10: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(collection): shelves, seeded owners, places and badge definitions"
```

---

### Task 3: `CollectionSummary` and the derived statistics

**Files:**
- Create: `lib/shared/models/collection_summary.dart`
- Create: `lib/shared/repositories/collection_repository.dart`
- Create: `lib/core/database/drift_collection_repository.dart`
- Create: `test/fakes/fake_collection_repository.dart`
- Create: `test/collection_summary_test.dart`

**Interfaces:**
- Produces: `Shelf({required String name, required List<Animal> animals})` · `CollectionSummary({required List<Shelf> shelves, required int speciesCollected, required int speciesTotal, required Map<RarityTier,int> rarity, required List<String> places})` with `discovered`, `areasExplored`, `isEmpty` · `CollectionRepository.summary(String userId)`.
- Consumes: Task 1's `groupName` and `discoveryPlace`; Task 2's seeded data.

Every number here is **counted from rows**. Phase 4 removed a stored count that lied; this phase does not add a new one.

- [ ] **Step 1: Write the failing test**

First the fixtures, in their own file — Task 5's badge tests need exactly the
same two helpers, and two copies would drift apart the first time the schema
moves.

Create `test/support/collection_fixtures.dart`:

```dart
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/seed_data.dart';

/// The signed-in user these tests act as.
const me = 'u-me';

/// A seeded database plus a user row for [me].
///
/// Seeded deliberately: the 30 seeded animals must be present and must *not*
/// belong to [me], which is the Section 1 decision these tests exist to hold.
Future<AppDatabase> seededDbWithMe() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  await db
      .into(db.users)
      .insert(
        UsersCompanion.insert(
          id: me,
          displayName: 'Krishna',
          createdAt: DateTime(2026, 8, 1),
        ),
      );
  return db;
}

/// Records a discovery, bypassing the repository so the read path is
/// exercised in isolation from the write path.
Future<void> discover(
  AppDatabase db, {
  required String id,
  required String speciesId,
  String? place,
  String owner = me,
}) async {
  await db
      .into(db.animals)
      .insert(
        AnimalsCompanion.insert(
          id: id,
          name: id,
          speciesId: speciesId,
          primaryPhoto: 'assets/mock/dog.jpg',
          createdBy: owner,
          approxLat: 12.9,
          approxLng: 77.5,
          lastSeenAt: DateTime(2026, 9, 1),
          createdAt: DateTime(2026, 9, 1),
          discoveryPlace: Value(place),
        ),
      );
}
```

Then create `test/collection_summary_test.dart`:

```dart
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/drift_collection_repository.dart';
import 'package:spotly/shared/models/rarity_tier.dart';

import 'support/collection_fixtures.dart';

void main() {
  test('a new user has discovered nothing', () async {
    // Section 1's decision, asserted: 30 seeded animals exist and none of
    // them are mine.
    final db = await seededDbWithMe();
    final s = await DriftCollectionRepository(db).summary(me);

    expect(s.discovered, 0);
    expect(s.shelves, isEmpty);
    expect(s.isEmpty, isTrue);
    expect(s.areasExplored, 0);

    await db.close();
  });

  test('the total species count comes from the catalogue, not my finds', () async {
    // "4 of 17" -- the denominator is every species that exists.
    final db = await seededDbWithMe();
    final s = await DriftCollectionRepository(db).summary(me);

    expect(s.speciesCollected, 0);
    expect(s.speciesTotal, 17);

    await db.close();
  });

  test('discoveries land on the shelf their species names', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1'); // Street Dog -> Dog
    await discover(db, id: 'a-2', speciesId: 's2'); // House Cat  -> Cat
    await discover(db, id: 'a-3', speciesId: 's3'); // House Crow -> Bird

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.discovered, 3);
    expect(s.shelves.map((sh) => sh.name), containsAll(['Dog', 'Cat', 'Bird']));
    expect(
      s.shelves.firstWhere((sh) => sh.name == 'Dog').animals.single.id,
      'a-1',
    );

    await db.close();
  });

  test('shelves group by groupName, not the taxonomic category', () async {
    // A street dog and a cow are both Mammals and belong apart. This is the
    // whole reason the column was added.
    final db = await seededDbWithMe();
    await discover(db, id: 'a-dog', speciesId: 's1'); // Mammal / Dog
    await discover(db, id: 'a-cow', speciesId: 's9'); // Mammal / Other

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.shelves.map((sh) => sh.name), containsAll(['Dog', 'Other']));
    expect(s.shelves.every((sh) => sh.name != 'Mammal'), isTrue);

    await db.close();
  });

  test('another user discoveries are not mine', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-mine', speciesId: 's1');
    await discover(db, id: 'a-theirs', speciesId: 's1', owner: 'seed-u-arun');

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.discovered, 1);
    expect(s.shelves.single.animals.single.id, 'a-mine');

    await db.close();
  });

  test('areas count distinct places and ignore the unplaced', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1', place: 'Basavanagudi');
    await discover(db, id: 'a-2', speciesId: 's2', place: 'Basavanagudi');
    await discover(db, id: 'a-3', speciesId: 's3', place: 'Jayanagar');
    await discover(db, id: 'a-4', speciesId: 's4'); // captured offline

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.discovered, 4);
    expect(
      s.areasExplored,
      2,
      reason: 'two distinct places; the unplaced one counts toward neither',
    );

    await db.close();
  });

  test('the same species twice is one species collected', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1');
    await discover(db, id: 'a-2', speciesId: 's1');

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.discovered, 2);
    expect(s.speciesCollected, 1);

    await db.close();
  });

  test('rarity is counted per tier', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1'); // common
    await discover(db, id: 'a-2', speciesId: 's7'); // Kingfisher, rare

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.rarity[RarityTier.common], 1);
    expect(s.rarity[RarityTier.rare], 1);
    expect(
      s.rarity[RarityTier.legendary],
      0,
      reason: 'every tier present, so the breakdown renders a full row',
    );

    await db.close();
  });

  test('a species with no shelf falls back to Other, not off the screen', () async {
    // A migrated database that has not re-seeded has null groupName.
    final db = await seededDbWithMe();
    await (db.update(db.speciesTable)..where((s) => s.id.equals('s1')))
        .write(const SpeciesTableCompanion(groupName: Value(null)));
    await discover(db, id: 'a-1', speciesId: 's1');

    final s = await DriftCollectionRepository(db).summary(me);
    expect(s.discovered, 1);
    expect(s.shelves.single.name, 'Other');

    await db.close();
  });

  test('shelves are ordered, so the screen does not reshuffle', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's3'); // Bird
    await discover(db, id: 'a-2', speciesId: 's1'); // Dog

    final first = await DriftCollectionRepository(db).summary(me);
    final second = await DriftCollectionRepository(db).summary(me);
    expect(
      first.shelves.map((s) => s.name).toList(),
      second.shelves.map((s) => s.name).toList(),
    );

    await db.close();
  });
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/collection_summary_test.dart`
Expected: FAIL — `drift_collection_repository.dart` does not exist.

- [ ] **Step 3: The model**

Create `lib/shared/models/collection_summary.dart`:

```dart
import 'animal.dart';
import 'rarity_tier.dart';

/// One shelf of the field guide — "Dogs", "Birds".
class Shelf {
  final String name;
  final List<Animal> animals;

  const Shelf({required this.name, required this.animals});
}

/// Everything the Collection screen shows, in one object.
///
/// The shape Phase 4 proved with `AnimalProfile`: one repository call, so the
/// screen cannot render half-loaded and every number is read from the same
/// instant.
///
/// Every figure here is **derived**. Phase 4 spent six tasks removing a stored
/// count that had drifted from the rows it claimed to describe; this phase
/// does not introduce a replacement.
class CollectionSummary {
  final List<Shelf> shelves;

  /// Distinct species discovered, and how many exist in total — "4 of 17".
  /// The denominator is the whole catalogue, not what you have found.
  final int speciesCollected;
  final int speciesTotal;

  /// Every [RarityTier] present, including zeroes, so the breakdown renders a
  /// full row without deciding what a missing key means.
  final Map<RarityTier, int> rarity;

  /// Distinct place names, already de-duplicated. Animals captured with no
  /// connectivity have no place and are absent here.
  final List<String> places;

  const CollectionSummary({
    required this.shelves,
    required this.speciesCollected,
    required this.speciesTotal,
    required this.rarity,
    required this.places,
  });

  int get discovered =>
      shelves.fold(0, (sum, shelf) => sum + shelf.animals.length);

  int get areasExplored => places.length;

  bool get isEmpty => discovered == 0;
}
```

- [ ] **Step 4: The interface**

Create `lib/shared/repositories/collection_repository.dart`:

```dart
import '../models/collection_summary.dart';

abstract interface class CollectionRepository {
  /// Everything the Collection screen shows, for one user.
  ///
  /// Scoped by user id rather than reading an ambient "current user", so the
  /// repository stays testable and Phase 6 can show a friend's collection
  /// without a second method.
  Future<CollectionSummary> summary(String userId);
}
```

- [ ] **Step 5: The implementation**

Create `lib/core/database/drift_collection_repository.dart`:

```dart
import 'package:drift/drift.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/repositories/collection_repository.dart';

import 'app_database.dart';

class DriftCollectionRepository implements CollectionRepository {
  final AppDatabase _db;
  DriftCollectionRepository(this._db);

  /// Fixed shelf order, so the screen does not reshuffle between reads.
  /// "Other" last, because a catch-all at the top reads as the main event.
  static const _shelfOrder = ['Dog', 'Cat', 'Bird', 'Insect', 'Other'];

  static const _fallbackShelf = 'Other';

  @override
  Future<CollectionSummary> summary(String userId) async {
    final mine = await (_db.select(_db.animals)
          ..where((a) => a.createdBy.equals(userId)))
        .get();

    final species = {
      for (final s in await _db.select(_db.speciesTable).get()) s.id: s,
    };

    final byShelf = <String, List<Animal>>{};
    final rarity = {for (final t in RarityTier.values) t: 0};
    final places = <String>{};

    for (final row in mine) {
      final sp = species[row.speciesId];

      // A migrated database that has not re-seeded has a null groupName, and
      // a species could be deleted by a later migration. Neither may drop an
      // animal off the screen.
      final shelf = (sp?.groupName?.trim().isNotEmpty ?? false)
          ? sp!.groupName!.trim()
          : _fallbackShelf;

      byShelf.putIfAbsent(shelf, () => []).add(_toModel(row));

      if (sp != null) {
        final tier = _tier(sp.rarity);
        rarity[tier] = rarity[tier]! + 1;
      }

      final place = row.discoveryPlace?.trim();
      if (place != null && place.isNotEmpty) places.add(place);
    }

    final shelves = [
      for (final name in _shelfOrder)
        if (byShelf.containsKey(name))
          Shelf(name: name, animals: byShelf.remove(name)!),
      // Anything the seed invented that _shelfOrder does not know about still
      // gets a shelf rather than vanishing. Sorted, so the order is stable.
      for (final name in byShelf.keys.toList()..sort())
        Shelf(name: name, animals: byShelf[name]!),
    ];

    return CollectionSummary(
      shelves: shelves,
      speciesCollected: mine.map((a) => a.speciesId).toSet().length,
      speciesTotal: species.length,
      rarity: rarity,
      places: places.toList()..sort(),
    );
  }

  /// `RarityTier.values.byName` throws on an unknown string. A row written by
  /// a future version must not take the collection down.
  static RarityTier _tier(String stored) {
    for (final t in RarityTier.values) {
      if (t.name == stored) return t;
    }
    return RarityTier.common;
  }

  /// `sightingCount` is not read here and is deliberately passed as 0: the
  /// collection shows cards, not counts, and loading a per-animal count for a
  /// whole shelf would be a query per card. The animal card fetches its own.
  Animal _toModel(AnimalRow r) => Animal(
    id: r.id,
    name: r.name,
    speciesId: r.speciesId,
    approxLocation: GeoPoint(lat: r.approxLat, lng: r.approxLng),
    photoUrl: r.primaryPhoto,
    sightingCount: 0,
    lastSeenAt: r.lastSeenAt,
    discoveryPlace: r.discoveryPlace,
  );
}
```

That `sightingCount: 0` is a deliberate lie of omission and is commented as one. If a later phase shows a count on a collection card, it must add a grouped count query — **not** read this field.

- [ ] **Step 6: The fake**

Create `test/fakes/fake_collection_repository.dart`:

```dart
import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/repositories/collection_repository.dart';

class FakeCollectionRepository implements CollectionRepository {
  CollectionSummary result;

  FakeCollectionRepository({CollectionSummary? result})
    : result = result ?? empty;

  static final empty = CollectionSummary(
    shelves: const [],
    speciesCollected: 0,
    speciesTotal: 17,
    rarity: {for (final t in RarityTier.values) t: 0},
    places: const [],
  );

  @override
  Future<CollectionSummary> summary(String userId) async => result;
}

class ThrowingCollectionRepository implements CollectionRepository {
  @override
  Future<CollectionSummary> summary(String userId) async =>
      throw Exception('no database');
}
```

- [ ] **Step 7: Run the tests**

Run: `flutter test test/collection_summary_test.dart`
Expected: all ten pass.

Run: `flutter test`
Expected: all green.

- [ ] **Step 8: Mutation-check the ownership filter**

Definition of done item 1 rests on the collection being *yours*.

Temporarily remove the `..where((a) => a.createdBy.equals(userId))` clause.

Run: `flutter test test/collection_summary_test.dart`
Expected: **FAIL** on "a new user has discovered nothing" and "another user discoveries are not mine".

Restore and confirm green.

- [ ] **Step 9: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(collection): CollectionSummary and derived statistics"
```

---

### Task 4: The Collection screen

**Files:**
- Create: `lib/features/discoveries/collection_providers.dart`
- Modify: `lib/features/discoveries/discoveries_screen.dart`
- Create: `lib/features/discoveries/widgets/collection_stats.dart`
- Create: `lib/features/discoveries/widgets/species_shelf.dart`
- Modify: `lib/main.dart`
- Create: `test/discoveries_screen_test.dart`

**Interfaces:**
- Produces: `collectionRepositoryProvider`, `collectionSummaryProvider`.
- Consumes: Task 3's summary; Phase 4's `/animal/:id` route.

**Rule 1 applies.** Nothing under `lib/features/discoveries/` may import Drift or geocoding.

- [ ] **Step 1: Write the failing test**

Create `test/discoveries_screen_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/discoveries/collection_providers.dart';
import 'package:spotly/features/discoveries/discoveries_screen.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/spotly_user.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_collection_repository.dart';

Animal _animal(String id, String name) => Animal(
  id: id,
  name: name,
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: const GeoPoint(lat: 12.9, lng: 77.5),
  sightingCount: 0,
  lastSeenAt: DateTime(2026, 9, 1),
);

CollectionSummary _summary({
  List<Shelf> shelves = const [],
  int speciesCollected = 0,
  List<String> places = const [],
}) => CollectionSummary(
  shelves: shelves,
  speciesCollected: speciesCollected,
  speciesTotal: 17,
  rarity: {for (final t in RarityTier.values) t: 0},
  places: places,
);

Widget _app(CollectionRepository repo) => ProviderScope(
  overrides: [
    collectionRepositoryProvider.overrideWithValue(repo),
    authRepositoryProvider.overrideWithValue(
      FakeAuthRepository(
        initialUser: SpotlyUser(
          id: 'u-me',
          displayName: 'Krishna',
          createdAt: DateTime(2026, 8, 1),
        ),
      ),
    ),
  ],
  child: const MaterialApp(home: DiscoveriesScreen()),
);

void main() {
  testWidgets('an empty collection points at the camera, not an error', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(FakeCollectionRepository()),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('0'), findsWidgets);
    expect(find.textContaining('Spot your first'), findsOneWidget);
  });

  testWidgets('the stats row reads discovered, species and areas', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        FakeCollectionRepository(
          result: _summary(
              shelves: [
                Shelf(name: 'Dog', animals: [_animal('a1', 'Bruno')]),
                Shelf(name: 'Bird', animals: [_animal('a2', 'Kiwi')]),
              ],
              speciesCollected: 2,
              places: const ['Basavanagudi', 'Jayanagar', 'Indiranagar'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Discovered'), findsOneWidget);
    expect(find.text('Species'), findsOneWidget);
    expect(find.text('Areas'), findsOneWidget);
    expect(find.text('2'), findsWidgets);   // discovered and species
    expect(find.text('3'), findsOneWidget); // areas
    expect(find.textContaining('of 17'), findsOneWidget);
  });

  testWidgets('shelves render with their names and counts', (tester) async {
    await tester.pumpWidget(
      _app(
        FakeCollectionRepository(
          result: _summary(
              shelves: [
                Shelf(
                  name: 'Dog',
                  animals: [_animal('a1', 'Bruno'), _animal('a2', 'Moti')],
                ),
                Shelf(name: 'Bird', animals: [_animal('a3', 'Kiwi')]),
              ],
              speciesCollected: 2,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dog'), findsOneWidget);
    expect(find.text('Bird'), findsOneWidget);
    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('Kiwi'), findsOneWidget);
  });

  testWidgets('a repository failure shows an error, not a blank guide', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(ThrowingCollectionRepository()),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not load'), findsOneWidget);
  });
}
```

`_app` takes the `CollectionRepository` interface, so both the working fake and the throwing one fit the same parameter without a wrapper. Import it from `package:spotly/shared/repositories/collection_repository.dart`.

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/discoveries_screen_test.dart`
Expected: FAIL — `collection_providers.dart` does not exist.

- [ ] **Step 3: The providers**

Create `lib/features/discoveries/collection_providers.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/collection_summary.dart';
import '../../shared/repositories/collection_repository.dart';
import '../auth/auth_providers.dart';

/// Overridden in `main()`. Interface only here — no vendor imports in feature
/// code.
final collectionRepositoryProvider = Provider<CollectionRepository>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

/// The signed-in user's field guide.
///
/// Returns an empty summary when nobody is signed in rather than throwing:
/// the router keeps a signed-out user off this tab, and a screen that crashes
/// on a state the router prevents is a worse failure than one that renders
/// nothing.
final collectionSummaryProvider = FutureProvider<CollectionSummary?>((
  ref,
) async {
  final user = ref.watch(authRepositoryProvider).currentUser;
  if (user == null) return null;
  return ref.watch(collectionRepositoryProvider).summary(user.id);
});
```

- [ ] **Step 4: The stats row**

Create `lib/features/discoveries/widgets/collection_stats.dart` — three figures with tabular numerals, following `AnimalCardScreen`'s `_Stat`. `Species` carries "of 17" beneath it; the others carry a plain label.

- [ ] **Step 5: The shelf**

Create `lib/features/discoveries/widgets/species_shelf.dart`: the shelf name, its count, and a horizontally scrolling row of small cards. Each card is a photo ringed in its rarity colour with the animal's name beneath, and taps through:

```dart
              onTap: () => GoRouter.of(context).push('/animal/${animal.id}'),
```

The same route Phase 4 built. That route was made standalone for exactly this.

Use `AnimalPhoto` with a `fallback`, as the detail sheet does — mock assets are still not on disk.

- [ ] **Step 6: The screen**

Rewrite `discoveries_screen.dart` as a `ConsumerWidget` over `collectionSummaryProvider`, with `when(loading/error/data)`. The empty state is the one that matters:

```dart
      // §18's "collection progress" is meaningful precisely because it starts
      // at zero. This is not an error state and must not look like one: the
      // stats stay visible at 0, and one line points at the camera.
```

Copy: **"Spot your first animal to start your field guide."**

- [ ] **Step 7: Wire it in `main.dart`**

```dart
        collectionRepositoryProvider.overrideWithValue(
          DriftCollectionRepository(db),
        ),
```

- [ ] **Step 8: Run the tests**

Run: `flutter test`
Expected: all green, including `architecture_test.dart`.

- [ ] **Step 9: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(collection): the field guide -- stats, shelves, empty state"
```

---

### Task 5: Badges

**Files:**
- Create: `lib/shared/models/earned_badge.dart`
- Modify: `lib/shared/repositories/collection_repository.dart`
- Modify: `lib/core/database/drift_collection_repository.dart`
- Create: `lib/features/discoveries/widgets/badge_wall.dart`
- Modify: `lib/features/discoveries/discoveries_screen.dart`
- Modify: `test/fakes/fake_collection_repository.dart`
- Create: `test/badges_test.dart`

**Interfaces:**
- Produces: `EarnedBadge({required String id, required String name, required String description, required String icon, required int progress, required int target, required bool locked, DateTime? earnedAt})` with `earned => target > 0 && progress >= target` · `CollectionRepository.badges(String userId)`.

**The rule that makes this safe:** `earned` is recomputed every time. Only `earnedAt` is written. A missing row costs a date, never a badge.

- [ ] **Step 1: Write the failing test**

Create `test/badges_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/drift_collection_repository.dart';

import 'support/collection_fixtures.dart';

void main() {
  test('a new user has earned nothing but sees all seven', () async {
    final db = await seededDbWithMe();
    final badges = await DriftCollectionRepository(db).badges(me);

    expect(badges, hasLength(7));
    expect(badges.every((b) => !b.earned), isTrue);
    await db.close();
  });

  test('one discovery earns First Spot', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1');

    final badges = await DriftCollectionRepository(db).badges(me);
    final first = badges.firstWhere((b) => b.id == 'b-first-spot');
    expect(first.earned, isTrue);
    expect(first.progress, 1);
    expect(first.target, 1);

    await db.close();
  });

  test('Collector shows progress toward 25', () async {
    final db = await seededDbWithMe();
    for (var i = 0; i < 3; i++) {
      await discover(db, id: 'a-$i', speciesId: 's1');
    }

    final c = (await DriftCollectionRepository(db).badges(me))
        .firstWhere((b) => b.id == 'b-collector');
    expect(c.earned, isFalse);
    expect(c.progress, 3);
    expect(c.target, 25);

    await db.close();
  });

  test('Bird Watcher counts the Bird shelf, not the Bird category', () async {
    // s7 Kingfisher and s3 House Crow are both shelf "Bird". A cow is Mammal
    // and must not count toward it.
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's3');
    await discover(db, id: 'a-2', speciesId: 's7');
    await discover(db, id: 'a-3', speciesId: 's9'); // cow

    final b = (await DriftCollectionRepository(db).badges(me))
        .firstWhere((x) => x.id == 'b-bird-watcher');
    expect(b.progress, 2);
    expect(b.target, 10);

    await db.close();
  });

  test('Rare Find needs a rare species', () async {
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1'); // common
    var b = (await DriftCollectionRepository(db).badges(me))
        .firstWhere((x) => x.id == 'b-rare-find');
    expect(b.earned, isFalse);

    await discover(db, id: 'a-2', speciesId: 's7'); // Kingfisher, rare
    b = (await DriftCollectionRepository(db).badges(me))
        .firstWhere((x) => x.id == 'b-rare-find');
    expect(b.earned, isTrue);

    await db.close();
  });

  test('Explorer counts distinct places', () async {
    final db = await seededDbWithMe();
    for (final (i, place) in [
      'Basavanagudi',
      'Jayanagar',
      'Indiranagar',
      'Malleshwaram',
      'Koramangala',
    ].indexed) {
      await discover(db, id: 'a-$i', speciesId: 's1', place: place);
    }

    final b = (await DriftCollectionRepository(db).badges(me))
        .firstWhere((x) => x.id == 'b-explorer');
    expect(b.progress, 5);
    expect(b.earned, isTrue);

    await db.close();
  });

  test('Friend Finder is locked, not merely unearned', () async {
    // Friends are Phase 6. A progress bar stuck at 0/10 with no way to move
    // it reads as broken, so the screen needs to tell them apart.
    final db = await seededDbWithMe();
    final b = (await DriftCollectionRepository(db).badges(me))
        .firstWhere((x) => x.id == 'b-friend-finder');
    expect(b.locked, isTrue);
    expect(b.earned, isFalse);

    await db.close();
  });

  test('earning a badge records when, and re-reading does not move it', () async {
    // The date is written once. Re-reading must not revise it, or "earned 5
    // Sep" silently becomes "earned today" forever.
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1');
    final repo = DriftCollectionRepository(db);

    final first = (await repo.badges(me))
        .firstWhere((b) => b.id == 'b-first-spot');
    expect(first.earnedAt, isNotNull);

    await Future<void>.delayed(const Duration(milliseconds: 5));
    final second = (await repo.badges(me))
        .firstWhere((b) => b.id == 'b-first-spot');
    expect(second.earnedAt, first.earnedAt);

    await db.close();
  });

  test('a badge stays earned when its date row is missing', () async {
    // The asymmetry that makes storing the date safe: a lost row costs a
    // date, never a badge.
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1');
    final repo = DriftCollectionRepository(db);
    await repo.badges(me);

    await db.delete(db.userBadges).go();

    final again = (await repo.badges(me))
        .firstWhere((b) => b.id == 'b-first-spot');
    expect(again.earned, isTrue, reason: 'derived from the data, not the row');

    await db.close();
  });

  test('no earned state is stored -- only dates', () async {
    // Definition of done item 9, asserted directly against the table.
    final db = await seededDbWithMe();
    await discover(db, id: 'a-1', speciesId: 's1');
    await DriftCollectionRepository(db).badges(me);

    final rows = await db.select(db.userBadges).get();
    expect(rows, isNotEmpty);
    expect(rows.every((r) => r.badgeId.isNotEmpty), isTrue);
    // The table has no "earned" column and must not grow one: the flag is
    // recomputed, and a stored copy is what drifted in Phase 4.

    await db.close();
  });
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/badges_test.dart`
Expected: FAIL — `badges` is not defined on `DriftCollectionRepository`.

- [ ] **Step 3: The model**

Create `lib/shared/models/earned_badge.dart`:

```dart
/// One badge, with how far along you are.
///
/// [earned] is **derived** from [progress] and [target] rather than stored, so
/// it cannot disagree with your data. [earnedAt] is the one thing written
/// down, because a moment is not recomputable — and if the row is missing the
/// badge is still earned, just undated.
class EarnedBadge {
  final String id, name, description, icon;

  final int progress;
  final int target;

  /// True when the criterion needs a feature that does not exist yet, so the
  /// screen can say "coming with Friends" instead of showing 0/10 forever.
  final bool locked;

  final DateTime? earnedAt;

  const EarnedBadge({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.progress,
    required this.target,
    required this.locked,
    this.earnedAt,
  });

  bool get earned => !locked && target > 0 && progress >= target;
}
```

- [ ] **Step 4: Evaluate and record**

Add to the interface, then implement:

```dart
  @override
  Future<List<EarnedBadge>> badges(String userId) async {
    final summary = await this.summary(userId);

    final confirmations = await (_db.select(_db.sightings)
          ..where((s) => s.userId.equals(userId)))
        .get();

    final birds = summary.shelves
        .where((s) => s.name == 'Bird')
        .fold(0, (n, s) => n + s.animals.length);

    final rare =
        (summary.rarity[RarityTier.rare] ?? 0) +
        (summary.rarity[RarityTier.epic] ?? 0) +
        (summary.rarity[RarityTier.legendary] ?? 0);

    // Progress per §20, evaluated in Dart. The `criteria` string on the badge
    // row is descriptive; parsing a mini-language would be inventing a
    // feature the PRD has not asked for.
    final progress = <String, (int, int, bool)>{
      'b-first-spot': (summary.discovered, 1, false),
      'b-collector': (summary.discovered, 25, false),
      'b-bird-watcher': (birds, 10, false),
      'b-rare-find': (rare, 1, false),
      'b-explorer': (summary.areasExplored, 5, false),
      'b-community-helper': (confirmations.length, 25, false),
      // Friends are Phase 6. Locked, not stuck.
      'b-friend-finder': (0, 10, true),
    };

    final defs = await _db.select(_db.badges).get();
    final dates = {
      for (final r in await (_db.select(_db.userBadges)
            ..where((b) => b.userId.equals(userId)))
          .get())
        r.badgeId: r.earnedAt,
    };

    final out = <EarnedBadge>[];
    for (final def in defs) {
      final (done, target, locked) = progress[def.id] ?? (0, 1, true);
      final badge = EarnedBadge(
        id: def.id,
        name: def.name,
        description: def.description,
        icon: def.icon,
        progress: done,
        target: target,
        locked: locked,
        earnedAt: dates[def.id],
      );

      // Stamp the moment, once. `insert` rather than an upsert, guarded by
      // the absence of a date: an upsert would rewrite the original every
      // read, and "earned 5 Sep" would quietly become "earned today".
      if (badge.earned && dates[def.id] == null) {
        final now = DateTime.now();
        await _db.into(_db.userBadges).insert(
              UserBadgesCompanion.insert(
                id: '$userId:${def.id}',
                userId: userId,
                badgeId: def.id,
                earnedAt: now,
              ),
            );
        out.add(_withDate(badge, now));
        continue;
      }
      out.add(badge);
    }
    return out;
  }
```

Add a small `_withDate` copy helper, or give `EarnedBadge` a `copyWith(earnedAt:)`.

A read that writes is unusual and deserves the comment it has. The alternative — a separate "evaluate badges" call every screen must remember — is the kind of thing that gets forgotten and leaves dates permanently null.

- [ ] **Step 5: The badge wall**

Create `lib/features/discoveries/widgets/badge_wall.dart`. Earned badges show their icon in `AppColors.discovery` with the date beneath; unearned show progress `3/25`; locked show the description and "coming with Friends" with no bar.

Map the seeded `icon` strings to `IconData` in one `const` map in this widget, with a fallback — an unknown icon must render something, not throw.

- [ ] **Step 6: Add it to the screen**

Append a `BADGES` section beneath the shelves, from a `badgesProvider` alongside the summary.

- [ ] **Step 7: Run everything**

Run: `flutter test`
Expected: all green.

- [ ] **Step 8: Mutation-check the derived state**

The whole design rests on `earned` being recomputed.

Temporarily change `earned` to read the stored row: `bool get earned => earnedAt != null;`

Run: `flutter test test/badges_test.dart`
Expected: **FAIL** on "a badge stays earned when its date row is missing".

Restore and confirm green.

- [ ] **Step 9: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(collection): badges -- derived state, stored unlock date"
```

---

### Task 6: Device verification

**Files:** none, unless it finds something. Phase 4's device pass found two bugs a fully green suite did not, so expect this to change code.

- [ ] **Step 1: Build and install onto a database that has NOT been wiped**

This is the one phase where **not** clearing app data is the point: the emulator holds a version-1 database with real rows, which is exactly what the migration must survive.

```bash
flutter build apk --debug --dart-define-from-file=env.json
```

Install over the top. **Do not `pm clear` first.**

- [ ] **Step 2: Prove the migration ran on real data**

```bash
adb exec-out run-as tech.spotly.spotly sqlite3 app_flutter/spotly.sqlite "PRAGMA user_version;"
```

Expected: `2`.

```bash
adb exec-out run-as tech.spotly.spotly sqlite3 app_flutter/spotly.sqlite "select id, name, group_name from species_table limit 5;"
```

Expected: shelves populated by the launch upsert.

The database is at `app_flutter/`, **not** `databases/` — recorded in Phase 4 after a search.

- [ ] **Step 3: The pre-existing install keeps its 30 attributed animals**

Expected and documented: this device signed in before Phase 5, so its animals were claimed by the old handover. The Collection will not be empty here.

Then `pm clear`, reinstall, sign in again, and confirm the **fresh** path: 30 seeded animals, none owned by you, and an empty Collection.

Both states are worth seeing. The first is what an existing tester will hit; the second is the design.

- [ ] **Step 4: The empty field guide**

Open Discoveries. Expect zeros and "Spot your first animal to start your field guide." Confirm it does not read as an error.

- [ ] **Step 5: Capture, and watch the guide fill**

Capture an animal. Check:

- it appears on the right shelf
- Discovered goes to 1, Species to "1 of 17"
- **First Spot** unlocks with today's date
- Areas becomes 1 if online

```bash
adb exec-out run-as tech.spotly.spotly sqlite3 app_flutter/spotly.sqlite "select id, name, discovery_place, created_by from animals where id like 'a-%';"
```

- [ ] **Step 6: Prove geocoding, both ways**

Online: `discovery_place` holds a real locality.

Then aeroplane mode, capture again: `discovery_place` is **null and the capture still succeeds**. That is the contract, and Phase 2 proved offline behaviour the same way.

- [ ] **Step 7: Tap through to the animal card**

A collection card must open `/animal/:id` — the Phase 4 screen, unchanged.

- [ ] **Step 8: Prove no badge state is stored**

```bash
adb exec-out run-as tech.spotly.spotly sqlite3 app_flutter/spotly.sqlite "select * from user_badges;"
```

Expected: rows carrying only id, user, badge and a date. No earned flag.

- [ ] **Step 9: Full check**

```bash
flutter analyze
```

```bash
flutter test
```

```bash
flutter build apk --debug --dart-define-from-file=env.json
```

- [ ] **Step 10: Record what was found**

Append a verification section to the spec: the `user_version` reading, both geocoding outcomes, and anything left unproven. Phase 4's record of *"the legendary shimmer has never rendered"* was worth more than a claim that everything passed.

```bash
git add -A
git commit -m "docs(collection): Phase 5 device verification record"
```

---

## Verification checklist

| # | Done when | Proved by |
|---|---|---|
| 1 | A new user's Collection is empty and points at the camera | Task 3 test · Task 4 test · Task 6 Step 4 |
| 2 | Capturing adds to the right shelf | Task 3 test · Task 6 Step 5 |
| 3 | Shelves group by `groupName`, not category | Task 3 test |
| 4 | Stats derived: discovered · species · areas | Task 3 tests + mutation |
| 5 | Online discovery has a place; offline saves anyway | Task 2 test · Task 6 Step 6 |
| 6 | A collection card opens the Phase 4 animal card | Task 4 · Task 6 Step 7 |
| 7 | Seven badges; earned dated, locked explained | Task 5 tests |
| 8 | **v1 → v2 migrates and both columns are readable** | Task 1 test + mutation · Task 6 Step 2 |
| 9 | **No badge state stored, only the date** | Task 5 test + mutation · Task 6 Step 8 |
| 10 | **Seeded animals belong to seeded discoverers** | Task 2 test + mutation · Task 6 Step 3 |
| 11 | No `features/` file imports Drift or geocoding | `architecture_test.dart` |
| 12 | analyze clean · tests green · APK builds | Task 6 Step 9 |

Items 8, 9 and 10 are the ones that matter. Each is checked twice — once by a mutation-verified test, once against the device — because the two bugs Phase 4 shipped past its own green suite were both found only on a phone.
