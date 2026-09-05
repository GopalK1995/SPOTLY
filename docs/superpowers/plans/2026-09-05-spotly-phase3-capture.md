# Spotly Phase 3 — Capture Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let someone photograph an animal, name it, record what they saw, and put it on the map — stored entirely on the device.

**Architecture:** `package:camera` is confined to `lib/core/camera/`, exposed to feature code as a presentational widget with an `onCaptured` callback — the same boundary shape `SpotlyMapView` uses. Publishing writes two rows (an animal and its first sighting) in one transaction. The stored coordinate is deliberately fuzzed; the exact position is never persisted.

**Tech Stack:** Flutter · Drift 2.34.3 · Riverpod 3.4.2 · go_router 17.5.0 · **camera 0.12.1 (new)** · **flutter_image_compress 2.5.1 (new)**

**Spec:** `docs/superpowers/specs/2026-09-05-spotly-phase3-capture-design.md`

## Global Constraints

Copied verbatim from the spec and from Phases 0–2. Every task's requirements implicitly include this section.

- **Rule 1 — Feature code must never import infrastructure or vendor packages.** Files under `lib/features/` may depend only on domain models, repository interfaces, and Riverpod providers. Enforced by `test/architecture_test.dart`.
- **Rule 2 — No mocking framework.** Every interface is tested through small hand-written fakes in `test/fakes/`.
- **The guard may only be strengthened.** Task 1 adds `package:camera` and `package:flutter_image_compress`. That is the only permitted change to `test/architecture_test.dart`. Removing or weakening any existing ban is forbidden.
- **Two new dependencies only:** `camera` and `flutter_image_compress`. Do **not** add `image_picker` — it resolves, but the in-app preview was chosen deliberately.
- **Keep `dependency_overrides: path_provider_android: 2.2.17`.** Removing it breaks the Android build. `flutter pub add` sometimes drops it.
- **The exact GPS position is never written to the database.** Fuzz before storing, in both the `animals` and `sightings` rows.
- **The §14 disclaimer text is exact:** `Spotly observations are community observations and are not medical diagnoses.`
- **Palette:** primary `#22C55E` · secondary `#38BDF8` · discovery `#FACC15` · surface `#FFFFFF` · background `#F0FDF4` · ink `#0F1E17`. Always via `AppColors`, never a literal `Color(0x...)`.
- **Builds use** `--dart-define-from-file=env.json` (gitignored).
- **Dart SDK `^3.13.1`**, JDK 21, Flutter 3.47.1+.

---

## What already exists (read before assuming)

The Phase 3 spec's first draft got two of these wrong by trusting the design docs over the code.

| Thing | Status |
|---|---|
| `Sighting` domain model | **Exists** — `lib/shared/models/sighting.dart`, but only `id`, `animalId`, `userId`, `observedAt`, `note?`. Missing photo, coordinates, health. **Extend it.** |
| `sightings` Drift table | Exists with `photo`, `lat`, `lng`, `healthObservation`, `notes`, `observedAt`, `createdAt` |
| `HealthObservation` | Does not exist |
| `AnimalRepository` | `nearby`, `byId`, `allSpecies`. No write method. |
| `AnimalMarker` / `AnimalDetailSheet` | Both call `Image.asset(animal.photoUrl)` — cannot load a file path |
| Explore FAB slot | Bottom-right holds `RecentreButton` at `bottom: 24 + padding.bottom` |
| Router | Top-level `GoRoute`s at `app_router.dart:83-85`. `authRedirect` already returns `null` for any signed-in, onboarded path, so `/capture` needs **no** redirect change — verify, don't edit |

### The collision that must be fixed first

`Animals` carries `@DataClassName('AnimalRow')`. `Sightings` carries **nothing**, so Drift generates a row class named `Sighting` — colliding exactly with the domain model above.

They coexist today only because no single file imports both. `DriftAnimalRepository.publish()` imports both by definition. Task 1 renames the row class **before** anything depends on the current name.

---

## File Structure

| Path | Responsibility | Task |
|---|---|---|
| `lib/core/database/app_database.dart` | *modify* — `@DataClassName('SightingRow')` | 1 |
| `lib/shared/models/health_observation.dart` | *create* — the §14 enum | 1 |
| `lib/shared/models/sighting.dart` | *modify* — add photo, location, health | 1 |
| `lib/shared/repositories/animal_repository.dart` | *modify* — add `publish` | 1 |
| `lib/shared/widgets/animal_photo.dart` | *create* — asset vs file | 1 |
| `lib/core/database/drift_animal_repository.dart` | *modify* — implement `publish` | 1 |
| `lib/core/database/seed_data.dart` | *modify* — extend species, make species seeding idempotent | 1 |
| `test/architecture_test.dart` | *modify* — add two bans | 1 |
| `lib/shared/utils/approximate_location.dart` | *create* — pure fuzzing | 2 |
| `lib/core/camera/spotly_camera_view.dart` | *create* — only file importing `camera` | 3 |
| `lib/core/camera/photo_store.dart` | *create* — compress and save | 3 |
| `lib/features/capture/capture_draft.dart` | *create* — in-progress state | 4 |
| `lib/features/capture/capture_providers.dart` | *create* | 4 |
| `lib/features/capture/screens/*.dart` | *create* — three screens | 4, 5 |
| `lib/features/explore/explore_screen.dart` | *modify* — + Spot FAB | 5 |
| `lib/navigation/app_router.dart` | *modify* — capture routes | 5 |

---

### Task 1: Models, the row rename, `publish`, and `AnimalPhoto`

**Files:**
- Modify: `lib/core/database/app_database.dart` (one annotation) + regenerate
- Create: `lib/shared/models/health_observation.dart`
- Modify: `lib/shared/models/sighting.dart`
- Modify: `lib/shared/repositories/animal_repository.dart`
- Modify: `lib/core/database/drift_animal_repository.dart`
- Modify: `lib/core/database/seed_data.dart`
- Create: `lib/shared/widgets/animal_photo.dart`
- Modify: `lib/features/explore/widgets/animal_marker.dart`, `.../animal_detail_sheet.dart`
- Modify: `test/architecture_test.dart:6-8`
- Modify: `test/fakes/fake_animal_repository.dart`
- Create: `test/publish_test.dart`, `test/animal_photo_test.dart`

**Interfaces:**
- Produces: `HealthObservation` enum (`healthy`, `needsAttention`, `injured`, `notSure`) with `label` · `Sighting({required String id, animalId, userId, String? photoPath, required GeoPoint location, required HealthObservation health, String? note, required DateTime observedAt})` · `AnimalRepository.publish({required Animal animal, required Sighting sighting})` · `AnimalPhoto({required String path, double? size, BoxFit fit, Widget Function()? fallback})` · Drift row class renamed `Sighting` → `SightingRow`.

- [ ] **Step 1: Add the two dependencies**

```bash
flutter pub add camera flutter_image_compress
```

Expected: `camera 0.12.1`, `flutter_image_compress 2.5.1`, no version-solving failure.

Then confirm `dependency_overrides: path_provider_android: 2.2.17` is still in `pubspec.yaml`. Put it back if `pub add` moved it.

- [ ] **Step 2: Rename the Drift row class before anything depends on it**

In `lib/core/database/app_database.dart`, add the annotation `Animals` already has:

```dart
@DataClassName('SightingRow')
class Sightings extends Table {
```

Then regenerate:

```bash
dart run build_runner build --delete-conflicting-outputs
```

Run: `flutter analyze`
Expected: clean. Nothing referenced the generated `Sighting` yet — that is precisely why this is Step 2 and not Step 9.

- [ ] **Step 3: Write the failing tests**

Create `test/publish_test.dart`:

```dart
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/sighting.dart';

Future<AppDatabase> _db() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  return db;
}

final _animal = Animal(
  id: 'new-1',
  name: 'Bruno',
  speciesId: 's1',
  photoUrl: '/data/user/0/tech.spotly.spotly/files/photos/new-1.jpg',
  approxLocation: const GeoPoint(lat: 12.9716, lng: 77.5946),
  sightingCount: 1,
  lastSeenAt: DateTime(2026, 9, 5),
);

final _sighting = Sighting(
  id: 'sig-1',
  animalId: 'new-1',
  userId: 'u-test',
  photoPath: '/data/user/0/tech.spotly.spotly/files/photos/new-1.jpg',
  location: const GeoPoint(lat: 12.9716, lng: 77.5946),
  health: HealthObservation.healthy,
  observedAt: DateTime(2026, 9, 5),
);

void main() {
  test('publishing writes the animal', () async {
    final db = await _db();
    await DriftAnimalRepository(db).publish(animal: _animal, sighting: _sighting);

    final row = await (db.select(db.animals)..where((t) => t.id.equals('new-1')))
        .getSingleOrNull();
    expect(row, isNotNull);
    expect(row!.name, 'Bruno');
    expect(row.speciesId, 's1');

    await db.close();
  });

  test('publishing also writes the first sighting', () async {
    // An animal profile is built FROM its sightings. If capture writes only
    // the animal, Phase 4's timeline is empty for every animal ever created.
    final db = await _db();
    await DriftAnimalRepository(db).publish(animal: _animal, sighting: _sighting);

    final rows = await (db.select(db.sightings)
          ..where((t) => t.animalId.equals('new-1')))
        .get();
    expect(rows, hasLength(1));
    expect(rows.single.userId, 'u-test');
    expect(rows.single.healthObservation, 'healthy');

    await db.close();
  });

  test('the new animal is returned by nearby()', () async {
    final db = await _db();
    final repo = DriftAnimalRepository(db);
    await repo.publish(animal: _animal, sighting: _sighting);

    final found = await repo.nearby(
        centre: const GeoPoint(lat: 12.9716, lng: 77.5946), radiusMetres: 1000);
    expect(found.map((a) => a.id), contains('new-1'));

    await db.close();
  });

  test('a failed sighting write does not leave a stranded animal', () async {
    // Both rows go in one transaction. Half a discovery -- an animal with no
    // sighting -- is worse than none, because nothing later notices.
    final db = await _db();
    final repo = DriftAnimalRepository(db);

    final broken = Sighting(
      id: 'sig-2',
      animalId: 'does-not-exist',   // violates the animal reference
      userId: 'u-test',
      location: const GeoPoint(lat: 1, lng: 1),
      health: HealthObservation.notSure,
      observedAt: DateTime(2026, 9, 5),
    );

    await expectLater(
      repo.publish(
          animal: Animal(
            id: 'new-2', name: 'X', speciesId: 'does-not-exist-either',
            photoUrl: '/x.jpg',
            approxLocation: const GeoPoint(lat: 1, lng: 1),
            sightingCount: 1, lastSeenAt: DateTime(2026, 9, 5),
          ),
          sighting: broken),
      throwsA(anything),
    );

    final stranded =
        await (db.select(db.animals)..where((t) => t.id.equals('new-2'))).get();
    expect(stranded, isEmpty, reason: 'the transaction must roll back');

    await db.close();
  });

  test('species seeding is additive, so an existing install gains new species',
      () async {
    // seedIfEmpty returns early when species exist, which would mean nobody
    // who installed before Phase 3 can ever pick a Bonnet Macaque.
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.into(db.speciesTable).insert(SpeciesTableCompanion.insert(
        id: 's1', name: 'Street Dog', category: 'Mammal',
        rarity: 'common', icon: 'dog'));

    await seedIfEmpty(db);

    final species = await db.select(db.speciesTable).get();
    expect(species.length, greaterThan(8),
        reason: 'the extended list must reach existing installs');

    await db.close();
  });
}
```

Create `test/animal_photo_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/widgets/animal_photo.dart';

void main() {
  testWidgets('an asset path renders as an asset image', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: AnimalPhoto(path: 'assets/mock/dog.jpg', size: 56),
    ));
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<AssetImage>());
  });

  testWidgets('a file path renders as a file image, not an asset',
      (tester) async {
    // The bug this widget exists to prevent: Image.asset cannot load a file
    // path, so every captured photo would fall back to the paw glyph -- and
    // the errorBuilder would hide the failure rather than surface it.
    await tester.pumpWidget(const MaterialApp(
      home: AnimalPhoto(path: '/data/user/0/app/files/photos/a1.jpg', size: 56),
    ));
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<FileImage>());
  });
}
```

- [ ] **Step 4: Run them to verify they fail**

Run: `flutter test test/publish_test.dart test/animal_photo_test.dart`
Expected: FAIL — `health_observation.dart` and `animal_photo.dart` do not exist, and `publish` is not defined.

- [ ] **Step 5: Write the health observation enum**

Create `lib/shared/models/health_observation.dart`:

```dart
/// The four observation states from PRD §14.
///
/// Deliberately observational, never diagnostic: Spotly reports what a
/// person saw, and §14 forbids anything that reads as a medical conclusion.
/// [notSure] exists so the field can be required without ever being a wall —
/// a health field people can skip is a health field people skip, and §32's
/// aggregate data would be worthless.
enum HealthObservation {
  healthy('Looks healthy'),
  needsAttention('Looks weak / needs attention'),
  injured('Visible injury'),
  notSure('Not sure');

  const HealthObservation(this.label);

  /// Shown to the user. Exact wording from §14.
  final String label;

  /// The mandatory §14 disclaimer. Exact wording — not paraphrasable.
  static const disclaimer =
      'Spotly observations are community observations and are not medical '
      'diagnoses.';
}
```

- [ ] **Step 6: Extend the Sighting model**

Replace `lib/shared/models/sighting.dart`:

```dart
import 'geo_point.dart';
import 'health_observation.dart';

/// One person's record of seeing one animal at one moment.
///
/// An animal's profile is built from these (PRD §12): the discoverer's own
/// sighting is the first, and Phase 6 appends confirmations from others.
///
/// [location] is already approximate by the time it reaches here — the exact
/// position is never stored. See `lib/shared/utils/approximate_location.dart`.
class Sighting {
  final String id;
  final String animalId;
  final String userId;
  final String? photoPath;
  final GeoPoint location;
  final HealthObservation health;
  final String? note;
  final DateTime observedAt;

  const Sighting({
    required this.id,
    required this.animalId,
    required this.userId,
    this.photoPath,
    required this.location,
    required this.health,
    this.note,
    required this.observedAt,
  });
}
```

- [ ] **Step 7: Add `publish` to the interface**

In `lib/shared/repositories/animal_repository.dart`, add the import and the method:

```dart
import 'package:spotly/shared/models/sighting.dart';
```

```dart
  /// Writes a new discovery: the animal and its first sighting, together.
  ///
  /// Both rows or neither. An animal with no sighting is a profile with an
  /// empty history that nothing later notices is broken.
  Future<void> publish({required Animal animal, required Sighting sighting});
```

- [ ] **Step 8: Implement it**

In `lib/core/database/drift_animal_repository.dart`, add imports for `drift`, `health_observation.dart` and `sighting.dart`, then:

```dart
  @override
  Future<void> publish({
    required Animal animal,
    required Sighting sighting,
  }) async {
    // One transaction: a stranded animal with no sighting is worse than a
    // failed capture, because the failure is silent.
    await _db.transaction(() async {
      await _db.into(_db.animals).insert(AnimalsCompanion.insert(
            id: animal.id,
            name: animal.name,
            speciesId: animal.speciesId,
            primaryPhoto: animal.photoUrl,
            createdBy: sighting.userId,
            approxLat: animal.approxLocation.lat,
            approxLng: animal.approxLocation.lng,
            lastSeenAt: animal.lastSeenAt,
            createdAt: DateTime.now(),
            sightingCount: Value(animal.sightingCount),
          ));

      await _db.into(_db.sightings).insert(SightingsCompanion.insert(
            id: sighting.id,
            animalId: sighting.animalId,
            userId: sighting.userId,
            photo: Value(sighting.photoPath),
            lat: sighting.location.lat,
            lng: sighting.location.lng,
            healthObservation: Value(sighting.health.name),
            notes: Value(sighting.note),
            observedAt: sighting.observedAt,
            createdAt: DateTime.now(),
          ));
    });
  }
```

- [ ] **Step 9: Extend the species list and make seeding additive**

In `lib/core/database/seed_data.dart`, extend `_species` so every PRD §11 category is reachable through a *specific* species:

```dart
const _species = [
  ('s1',  'Street Dog',     'Mammal', 'common',    'dog'),
  ('s2',  'House Cat',      'Mammal', 'common',    'cat'),
  ('s3',  'House Crow',     'Bird',   'common',    'crow'),
  ('s4',  'Rock Pigeon',    'Bird',   'common',    'pigeon'),
  ('s5',  'Palm Squirrel',  'Mammal', 'uncommon',  'squirrel'),
  ('s6',  'Garden Lizard',  'Reptile','uncommon',  'lizard'),
  ('s7',  'Kingfisher',     'Bird',   'rare',      'kingfisher'),
  ('s8',  'Slender Loris',  'Mammal', 'legendary', 'loris'),
  // Added in Phase 3 so PRD §11's categories are all reachable.
  ('s9',  'Indian Cow',     'Mammal', 'common',    'cow'),
  ('s10', 'Goat',           'Mammal', 'common',    'goat'),
  ('s11', 'Horse',          'Mammal', 'rare',      'horse'),
  ('s12', 'Bonnet Macaque', 'Mammal', 'uncommon',  'monkey'),
  ('s13', 'Grey Langur',    'Mammal', 'rare',      'langur'),
  ('s14', 'Common Myna',    'Bird',   'common',    'myna'),
  ('s15', 'Rose-ringed Parakeet', 'Bird', 'uncommon', 'parakeet'),
  ('s16', 'Blue Tiger Butterfly', 'Insect', 'uncommon', 'butterfly'),
  ('s17', 'Other',          'Other',  'common',    'paw'),
];
```

Then split the seeding so species are always reconciled while animals stay guarded:

```dart
Future<void> seedIfEmpty(AppDatabase db) async {
  // Species are upserted every launch, not guarded by the emptiness check.
  // Otherwise anyone who installed before Phase 3 could never pick a Bonnet
  // Macaque: the early return below would skip them forever.
  await db.batch((b) {
    for (final (id, name, cat, rarity, icon) in _species) {
      b.insert(
        db.speciesTable,
        SpeciesTableCompanion.insert(
            id: id, name: name, category: cat, rarity: rarity, icon: icon),
        onConflict: DoUpdate((_) => SpeciesTableCompanion(
            name: Value(name),
            category: Value(cat),
            rarity: Value(rarity),
            icon: Value(icon))),
      );
    }
  });

  final existingAnimals = await db.select(db.animals).get();
  if (existingAnimals.isNotEmpty) return;

  // ... the existing 30-animal seed, unchanged ...
}
```

Note the guard changed from "species exist" to "animals exist". Keep the rest of the animal seeding exactly as it is.

- [ ] **Step 10: Write the AnimalPhoto widget**

Create `lib/shared/widgets/animal_photo.dart`:

```dart
import 'dart:io';

import 'package:flutter/material.dart';

/// Renders an animal's photo from either kind of path.
///
/// Seeded animals carry asset paths (`assets/mock/dog.jpg`); captured animals
/// carry a file path on disk. `Image.asset` cannot load the latter, so before
/// this widget every captured photo fell back to the paw glyph — and the
/// `errorBuilder` hid the failure rather than surfacing it.
class AnimalPhoto extends StatelessWidget {
  final String path;
  final double? size;
  final BoxFit fit;
  final Widget Function()? fallback;

  const AnimalPhoto({
    super.key,
    required this.path,
    this.size,
    this.fit = BoxFit.cover,
    this.fallback,
  });

  bool get _isAsset => path.startsWith('assets/');

  @override
  Widget build(BuildContext context) {
    Widget onError(BuildContext _, Object __, StackTrace? ___) =>
        fallback?.call() ?? const SizedBox.shrink();

    return _isAsset
        ? Image.asset(path,
            width: size, height: size, fit: fit, errorBuilder: onError)
        : Image.file(File(path),
            width: size, height: size, fit: fit, errorBuilder: onError);
  }
}
```

- [ ] **Step 11: Point both call sites at it**

In `lib/features/explore/widgets/animal_marker.dart`, replace the `Image.asset(...)` block with:

```dart
            child: AnimalPhoto(
              path: animal.photoUrl,
              fit: BoxFit.cover,
              fallback: () => Container(
                color: ringColor.withValues(alpha: 0.25),
                alignment: Alignment.center,
                child: Icon(Icons.pets, color: ringColor, size: size * 0.5),
              ),
            ),
```

In `lib/features/explore/widgets/animal_detail_sheet.dart`, replace its `Image.asset(...)` with:

```dart
                  child: AnimalPhoto(
                    path: animal.photoUrl,
                    fit: BoxFit.cover,
                    fallback: () => ColoredBox(
                      color: tierColor.withValues(alpha: 0.2),
                      child: Icon(Icons.pets, color: tierColor, size: 32),
                    ),
                  ),
```

Add `import '../../../shared/widgets/animal_photo.dart';` to both.

- [ ] **Step 12: Update the fake**

In `test/fakes/fake_animal_repository.dart`, add to both `FakeAnimalRepository` and `ThrowingAnimalRepository`:

```dart
  // FakeAnimalRepository — records what was published so tests can assert it.
  final published = <({Animal animal, Sighting sighting})>[];

  @override
  Future<void> publish({required Animal animal, required Sighting sighting}) async =>
      published.add((animal: animal, sighting: sighting));
```

```dart
  // ThrowingAnimalRepository
  @override
  Future<void> publish({required Animal animal, required Sighting sighting}) async =>
      throw Exception('no database');
```

- [ ] **Step 13: Run the tests to verify they pass**

Run: `flutter test test/publish_test.dart test/animal_photo_test.dart`
Expected: PASS, 7 tests.

- [ ] **Step 14: Strengthen the architecture guard**

```dart
    const banned = ['package:drift', 'package:flutter_map', 'package:geolocator',
                    'package:supabase', 'package:sqlite',
                    'package:shared_preferences', 'package:vector_map_tiles',
                    'package:camera', 'package:flutter_image_compress'];
```

The **only** sanctioned edit to this file. Do not remove or reword any existing entry.

- [ ] **Step 15: Prove the new bans catch something**

```bash
printf "import 'package:camera/camera.dart';\n" > lib/features/_probe.dart
```

Run: `flutter test test/architecture_test.dart`
Expected: **FAIL**, naming `lib/features/_probe.dart imports package:camera`.

```bash
rm lib/features/_probe.dart
```

Run again. Expected: PASS.

- [ ] **Step 16: Commit**

Run: `flutter analyze && flutter test`
Expected: analyzer clean, everything green.

```bash
git add -A
git commit -m "feat(capture): publish writes an animal and its first sighting"
```

---

### Task 2: Approximate location

**Files:**
- Create: `lib/shared/utils/approximate_location.dart`
- Create: `test/approximate_location_test.dart`

**Interfaces:**
- Produces: `GeoPoint approximate(GeoPoint exact, String seed)` and `const approximateOffsetMetres = 150.0`.

**Why this is its own task:** it is a privacy control. PRD §25 says public location is approximate; a bug here leaks where someone actually stood. Pure functions with no plugins and no I/O, so it can be tested exhaustively — which matters more here than convenience.

- [ ] **Step 1: Write the failing test**

Create `test/approximate_location_test.dart`:

```dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/utils/approximate_location.dart';

const _exact = GeoPoint(lat: 12.9716, lng: 77.5946);

double _metres(GeoPoint a, GeoPoint b) {
  const r = 6371000.0;
  final dLat = (b.lat - a.lat) * pi / 180, dLng = (b.lng - a.lng) * pi / 180;
  final h = sin(dLat / 2) * sin(dLat / 2) +
      cos(a.lat * pi / 180) * cos(b.lat * pi / 180) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * asin(sqrt(h));
}

void main() {
  test('the result is never the exact position', () {
    final fuzzed = approximate(_exact, 'animal-1');
    expect(fuzzed, isNot(_exact));
  });

  test('the offset is roughly the documented distance', () {
    final d = _metres(_exact, approximate(_exact, 'animal-1'));
    expect(d, greaterThan(50));
    expect(d, lessThan(300));
  });

  test('the same animal always fuzzes to the same point', () {
    // Otherwise the pin wanders every time the map redraws, which looks like
    // a bug and quietly reveals the true centre by averaging.
    final a = approximate(_exact, 'animal-1');
    final b = approximate(_exact, 'animal-1');
    expect(a, b);
  });

  test('different animals fuzz in different directions', () {
    final a = approximate(_exact, 'animal-1');
    final b = approximate(_exact, 'animal-2');
    expect(a, isNot(b));
  });

  test('averaging many fuzzed points does not recover the exact position', () {
    // The attack this defends against: 200 sightings at one address, averaged,
    // would land on the address itself if the offset were random per read.
    // Deterministic offsets mean the average stays offset too.
    final points = List.generate(200, (i) => approximate(_exact, 'a$i'));
    final avgLat = points.map((p) => p.lat).reduce((x, y) => x + y) / points.length;
    final avgLng = points.map((p) => p.lng).reduce((x, y) => x + y) / points.length;
    final drift = _metres(_exact, GeoPoint(lat: avgLat, lng: avgLng));
    expect(drift, greaterThan(5),
        reason: 'averaging must not converge on the true point');
  });

  test('works at the equator and at high latitude', () {
    for (final p in [
      const GeoPoint(lat: 0, lng: 0),
      const GeoPoint(lat: 71.0, lng: 25.0),
      const GeoPoint(lat: -33.9, lng: 151.2),
    ]) {
      final d = _metres(p, approximate(p, 'x'));
      expect(d, greaterThan(50), reason: 'at $p');
      expect(d, lessThan(300), reason: 'at $p');
    }
  });

  test('stays within valid coordinate bounds near the poles', () {
    final f = approximate(const GeoPoint(lat: 89.999, lng: 179.999), 'pole');
    expect(f.lat, inInclusiveRange(-90, 90));
    expect(f.lng, inInclusiveRange(-180, 180));
  });
}
```

The averaging test is the one that matters. A naive implementation using `Random()` per call passes every other test and fails this one — and it is exactly the implementation someone reaches for first.

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/approximate_location_test.dart`
Expected: FAIL — `approximate` is not defined.

- [ ] **Step 3: Implement it**

Create `lib/shared/utils/approximate_location.dart`:

```dart
import 'dart:math';

import '../models/geo_point.dart';

/// How far a published coordinate sits from the real one.
const approximateOffsetMetres = 150.0;

/// Returns a coordinate near [exact] but never equal to it.
///
/// PRD §25 requires public locations to be approximate. The exact position is
/// never stored anywhere — an approximation you can reverse is not one, and
/// keeping the true coordinate "just in case" is how location data leaks.
///
/// The offset is derived from [seed] (the animal's id) rather than a random
/// number, for two reasons:
///
///  * the pin must not wander between reads, which would look like a bug;
///  * a per-read random offset averages back to the true position given
///    enough samples, which defeats the whole point. A fixed offset per
///    animal does not.
GeoPoint approximate(GeoPoint exact, String seed) {
  // A stable angle in [0, 2π) from the seed's hash.
  final bearing = (seed.hashCode.abs() % 3600) / 3600 * 2 * pi;

  const metresPerDegreeLat = 111320.0;
  final dLat = approximateOffsetMetres * cos(bearing) / metresPerDegreeLat;

  // Longitude degrees shrink towards the poles. Clamped so the divisor cannot
  // reach zero at 90°, which would send the offset to infinity.
  final latRadians = exact.lat * pi / 180;
  final metresPerDegreeLng =
      max(metresPerDegreeLat * cos(latRadians).abs(), 1.0);
  final dLng = approximateOffsetMetres * sin(bearing) / metresPerDegreeLng;

  return GeoPoint(
    lat: (exact.lat + dLat).clamp(-90.0, 90.0),
    lng: _wrapLongitude(exact.lng + dLng),
  );
}

/// Keeps longitude in [-180, 180] across the antimeridian.
double _wrapLongitude(double lng) {
  var l = lng;
  while (l > 180) {
    l -= 360;
  }
  while (l < -180) {
    l += 360;
  }
  return l;
}
```

- [ ] **Step 4: Run it to verify it passes**

Run: `flutter test test/approximate_location_test.dart`
Expected: PASS, 7 tests.

- [ ] **Step 5: Mutation-check the determinism**

The averaging defence is the point of this file. Prove the test catches its absence.

Temporarily replace the bearing line with a random one:

```dart
  final bearing = Random().nextDouble() * 2 * pi;   // MUTATION
```

Run: `flutter test test/approximate_location_test.dart`
Expected: **FAIL** on "the same animal always fuzzes to the same point", and likely on the averaging test too.

If both still pass, the tests are decorative — strengthen them before continuing. Restore and confirm green.

- [ ] **Step 6: Commit**

Run: `flutter analyze && flutter test`

```bash
git add -A
git commit -m "feat(capture): deterministic location fuzzing for published coordinates"
```

---

### Task 3: Camera view and photo store

**Files:**
- Create: `lib/core/camera/spotly_camera_view.dart`
- Create: `lib/core/camera/photo_store.dart`
- Create: `lib/shared/repositories/photo_store.dart` (the interface)
- Create: `test/fakes/fake_photo_store.dart`
- Modify: `android/app/src/main/AndroidManifest.xml`

**Interfaces:**
- Produces: `PhotoStore` interface with `Future<String> save(String tempPath, String id)` and `Future<void> discard(String path)` · `FilePhotoStore()` implementing it · `SpotlyCameraView({required void Function(String tempPath) onCaptured, required VoidCallback onCancel, Widget Function(Object error)? errorBuilder})`.

**Rule 1 boundary:** `spotly_camera_view.dart` is the only file in the app allowed to import `package:camera`; `photo_store.dart` (core) is the only one importing `flutter_image_compress`. Feature code sees a widget with a callback and a pure-Dart interface — the same shape as `SpotlyMapView`.

- [ ] **Step 1: Declare the camera permission**

In `android/app/src/main/AndroidManifest.xml`, alongside the existing permissions:

```xml
    <uses-permission android:name="android.permission.CAMERA"/>
```

Phase 1 deliberately deferred *requesting* this to first use — which is now. The `camera` plugin prompts on `initialize()`, so no permission-handler package is needed.

- [ ] **Step 2: Write the failing test for the photo store**

Create `test/photo_store_test.dart`:

```dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/camera/photo_store.dart';

// Only `discard` is tested here, and it touches the filesystem directly
// without `getApplicationDocumentsDirectory`. Mocking path_provider would
// mean importing path_provider_platform_interface, which is a *transitive*
// dependency — importing it directly trips depend_on_referenced_packages,
// the same lint that bit the profile screen in Phase 1.
void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spotly_photo_test');
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  test('discard removes the file', () async {
    final f = File('${tmp.path}/temp.jpg')..writeAsBytesSync([1, 2, 3]);
    await const FilePhotoStore().discard(f.path);
    expect(f.existsSync(), isFalse);
  });

  test('discarding a file that is already gone does not throw', () async {
    // Abandoning a capture twice, or after the OS cleared its temp dir, must
    // not crash the app on the way out.
    await expectLater(
      const FilePhotoStore().discard('${tmp.path}/never_existed.jpg'),
      completes,
    );
  });
}
```

Compression itself is not unit-tested: `flutter_image_compress` is a native plugin with no Dart fallback, so a test would only assert that a method channel was called. It is verified for real in Task 6 by checking the stored file's size on device.

- [ ] **Step 3: Run it to verify it fails**

Run: `flutter test test/photo_store_test.dart`
Expected: FAIL — `photo_store.dart` does not exist.

- [ ] **Step 4: Write the interface**

Create `lib/shared/repositories/photo_store.dart`:

```dart
/// Where captured photos live on the device. Pure Dart, zero package imports.
///
/// Feature code depends on this; `FilePhotoStore` in `lib/core/camera/` is the
/// only implementation, and the only place `flutter_image_compress` appears.
abstract interface class PhotoStore {
  /// Compresses [tempPath] and stores it permanently under [id].
  /// Returns the stored file's path, which becomes `Animal.photoUrl`.
  Future<String> save(String tempPath, String id);

  /// Deletes a photo. Safe to call when the file is already gone.
  Future<void> discard(String path);
}
```

- [ ] **Step 5: Implement it**

Create `lib/core/camera/photo_store.dart`:

```dart
import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';

import '../../shared/repositories/photo_store.dart';

/// Stores photos in the app's documents directory, compressed.
///
/// PRD §26 says compress before upload — but upload is Phase 8, and an
/// uncompressed 12MP photo is around 4 MB. Thirty discoveries would be ~120 MB
/// of device storage for a feature that has not shipped. So compression
/// happens at capture and the original is never kept.
class FilePhotoStore implements PhotoStore {
  const FilePhotoStore();

  /// Long edge in pixels. Enough to identify an animal, roughly a tenth the
  /// size of the original.
  static const maxDimension = 1600;
  static const quality = 85;

  @override
  Future<String> save(String tempPath, String id) async {
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/photos');
    await dir.create(recursive: true);
    final target = '${dir.path}/$id.jpg';

    final result = await FlutterImageCompress.compressAndGetFile(
      tempPath,
      target,
      minWidth: maxDimension,
      minHeight: maxDimension,
      quality: quality,
    );

    if (result == null) {
      // Compression failed (unsupported format, out of space). Keep the photo
      // rather than lose the discovery — an animal that has wandered off is
      // not re-photographable.
      await File(tempPath).copy(target);
    }

    await discard(tempPath);
    return target;
  }

  @override
  Future<void> discard(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
```

The fallback in `save` is deliberate: a failed compression must not cost the user their photo.

- [ ] **Step 6: Write the fake**

Create `test/fakes/fake_photo_store.dart`:

```dart
import 'package:spotly/shared/repositories/photo_store.dart';

class FakePhotoStore implements PhotoStore {
  final saved = <({String tempPath, String id})>[];
  final discarded = <String>[];

  @override
  Future<String> save(String tempPath, String id) async {
    saved.add((tempPath: tempPath, id: id));
    return '/fake/photos/$id.jpg';
  }

  @override
  Future<void> discard(String path) async => discarded.add(path);
}
```

- [ ] **Step 7: Run the test to verify it passes**

Run: `flutter test test/photo_store_test.dart`
Expected: PASS, 2 tests.

- [ ] **Step 8: Write the camera view**

Create `lib/core/camera/spotly_camera_view.dart`:

```dart
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The one file in this app allowed to import `package:camera`.
///
/// A presentational widget: it shows a viewfinder and a shutter, and hands the
/// captured file's path back through [onCaptured]. It knows nothing about
/// animals, species or the database — `lib/features/capture/` owns all of
/// that and never names the vendor. The same boundary shape as
/// `SpotlyMapView`'s `markerBuilder`.
///
/// **On the emulator:** the virtual camera is a synthetic scene and
/// initialisation is unreliable. [errorBuilder] exists so a failure shows a
/// readable message instead of a frozen black rectangle.
class SpotlyCameraView extends StatefulWidget {
  final void Function(String tempPath) onCaptured;
  final VoidCallback onCancel;
  final Widget Function(Object error)? errorBuilder;

  const SpotlyCameraView({
    super.key,
    required this.onCaptured,
    required this.onCancel,
    this.errorBuilder,
  });

  @override
  State<SpotlyCameraView> createState() => _SpotlyCameraViewState();
}

class _SpotlyCameraViewState extends State<SpotlyCameraView>
    with WidgetsBindingObserver {
  CameraController? _controller;
  Object? _error;
  bool _capturing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw StateError('No camera on this device');
      final controller = CameraController(
        cameras.first,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Releasing the camera when backgrounded is not optional: Android revokes
  /// it anyway, and a controller left holding a dead handle throws on resume.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      controller.dispose();
      _controller = null;
    } else if (state == AppLifecycleState.resumed) {
      _start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _shutter() async {
    final controller = _controller;
    if (controller == null || _capturing) return;
    setState(() => _capturing = true);
    try {
      final file = await controller.takePicture();
      widget.onCaptured(file.path);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) {
      return widget.errorBuilder?.call(error) ?? _DefaultCameraError(error: error);
    }

    final controller = _controller;
    if (controller == null) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreview(controller),
        Positioned(
          left: 0,
          right: 0,
          bottom: 40,
          child: Center(
            child: _ShutterButton(busy: _capturing, onPressed: _shutter),
          ),
        ),
        Positioned(
          left: 8,
          top: 8,
          child: SafeArea(
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: widget.onCancel,
            ),
          ),
        ),
      ],
    );
  }
}

class _ShutterButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onPressed;

  const _ShutterButton({required this.busy, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Take photo',
      child: GestureDetector(
        onTap: busy ? null : onPressed,
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: busy ? 0.4 : 0.9),
            border: Border.all(color: AppColors.primary, width: 4),
          ),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(22),
                  child: CircularProgressIndicator(strokeWidth: 3),
                )
              : null,
        ),
      ),
    );
  }
}

class _DefaultCameraError extends StatelessWidget {
  final Object error;
  const _DefaultCameraError({required this.error});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined,
                  size: 56, color: Colors.white54),
              const SizedBox(height: 16),
              const Text(
                'The camera is not available',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Check that Spotly has camera permission, then try again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 9: Verify and commit**

Run: `flutter analyze`
Expected: no issues.

Run: `flutter test`
Expected: all green — no widget test renders `SpotlyCameraView`, because `availableCameras()` has no Dart fallback in `flutter_test`. It is exercised on device in Task 6.

```bash
git add -A
git commit -m "feat(capture): camera preview and compressed photo storage"
```

---

### Task 4: The capture form

**Files:**
- Create: `lib/features/capture/capture_draft.dart`
- Create: `lib/features/capture/capture_providers.dart`
- Create: `lib/features/capture/screens/capture_details_screen.dart`
- Create: `test/capture_details_test.dart`

**Interfaces:**
- Consumes: `HealthObservation`, `Species`, `AnimalRepository`, `PhotoStore` (Tasks 1, 3).
- Produces: `CaptureDraft` (immutable, `copyWith`) · `captureDraftProvider` (`NotifierProvider<CaptureDraftNotifier, CaptureDraft>`) · `photoStoreProvider` · `CaptureDetailsScreen`.

**Rule 1:** everything here is under `lib/features/`. No `camera`, no `flutter_image_compress`, no Drift.

- [ ] **Step 1: Write the failing test**

Create `test/capture_details_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/capture/capture_providers.dart';
import 'package:spotly/features/capture/screens/capture_details_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/species.dart';
import 'fakes/fake_animal_repository.dart';

const _species = [
  Species(id: 's1', name: 'Street Dog', category: 'Mammal',
      rarity: RarityTier.common, icon: 'dog'),
  Species(id: 's8', name: 'Slender Loris', category: 'Mammal',
      rarity: RarityTier.legendary, icon: 'loris'),
];

Widget _screen() => ProviderScope(
      overrides: [
        animalRepositoryProvider
            .overrideWithValue(FakeAnimalRepository(species: _species)),
        captureDraftProvider.overrideWith(() =>
            CaptureDraftNotifier(const CaptureDraft(photoPath: '/tmp/shot.jpg'))),
      ],
      child: const MaterialApp(home: CaptureDetailsScreen()),
    );

void main() {
  testWidgets('the §14 disclaimer is on screen with the observation picker',
      (tester) async {
    // PRD §14 requires this wording. It exists for an ethical reason, so it
    // is asserted rather than left as markup a refactor can quietly drop.
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    expect(find.text(HealthObservation.disclaimer), findsOneWidget);
  });

  testWidgets('every §14 observation state is offered', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    for (final o in HealthObservation.values) {
      expect(find.text(o.label), findsOneWidget, reason: 'missing ${o.name}');
    }
  });

  testWidgets('Continue is blocked until species, name and observation are set',
      (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continue'));
    expect(button.onPressed, isNull, reason: 'nothing chosen yet');
  });

  testWidgets('filling the required fields enables Continue', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Street Dog'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Bruno');
    await tester.tap(find.text('Looks healthy'));
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continue'));
    expect(button.onPressed, isNotNull);
  });

  testWidgets('"Not sure" satisfies the observation requirement',
      (tester) async {
    // Observation is required, but must never be a wall: someone who cannot
    // tell must still be able to log the animal.
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Street Dog'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Bruno');
    await tester.tap(find.text('Not sure'));
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continue'));
    expect(button.onPressed, isNotNull);
  });

  testWidgets('characteristics are optional', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Street Dog'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Bruno');
    await tester.tap(find.text('Looks healthy'));
    await tester.pumpAndSettle();

    // Nothing typed into the characteristics field, and Continue still works.
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Continue'))
          .onPressed,
      isNotNull,
    );
  });
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/capture_details_test.dart`
Expected: FAIL — `capture_providers.dart` does not exist.

- [ ] **Step 3: Write the draft**

Create `lib/features/capture/capture_draft.dart`:

```dart
import '../../shared/models/health_observation.dart';

/// A capture in progress, carried across the three screens.
///
/// Immutable so a half-finished draft cannot be mutated from two places, and
/// so "has the user actually chosen an observation?" stays answerable —
/// a nullable [health] is what makes the requirement enforceable.
class CaptureDraft {
  final String? photoPath;
  final String? speciesId;
  final String name;
  final String characteristics;
  final HealthObservation? health;

  const CaptureDraft({
    this.photoPath,
    this.speciesId,
    this.name = '',
    this.characteristics = '',
    this.health,
  });

  /// Everything PRD §11 marks as required. Characteristics are excluded
  /// deliberately: §11 says "optionally".
  bool get isComplete =>
      photoPath != null &&
      speciesId != null &&
      name.trim().isNotEmpty &&
      health != null;

  CaptureDraft copyWith({
    String? photoPath,
    String? speciesId,
    String? name,
    String? characteristics,
    HealthObservation? health,
  }) =>
      CaptureDraft(
        photoPath: photoPath ?? this.photoPath,
        speciesId: speciesId ?? this.speciesId,
        name: name ?? this.name,
        characteristics: characteristics ?? this.characteristics,
        health: health ?? this.health,
      );
}
```

- [ ] **Step 4: Write the providers**

Create `lib/features/capture/capture_providers.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/health_observation.dart';
import '../../shared/repositories/photo_store.dart';
import 'capture_draft.dart';

/// Overridden in `main()` with `FilePhotoStore`. Interface only here — no
/// vendor imports in feature code.
final photoStoreProvider = Provider<PhotoStore>(
    (ref) => throw UnimplementedError('overridden in main()'));

class CaptureDraftNotifier extends Notifier<CaptureDraft> {
  /// Tests start from "photo already taken", which `flutter_test` cannot
  /// produce because it has no camera. An injected initial value is the seam;
  /// mutating `state` before `build()` has run throws.
  CaptureDraftNotifier([this._initial = const CaptureDraft()]);

  final CaptureDraft _initial;

  @override
  CaptureDraft build() => _initial;

  void photoTaken(String path) => state = state.copyWith(photoPath: path);
  void species(String id) => state = state.copyWith(speciesId: id);
  void name(String value) => state = state.copyWith(name: value);
  void characteristics(String value) =>
      state = state.copyWith(characteristics: value);
  void health(HealthObservation value) => state = state.copyWith(health: value);

  /// Clears the draft. Called after publishing and after discarding, so a
  /// second capture never inherits the first one's answers.
  void reset() => state = const CaptureDraft();
}

final captureDraftProvider =
    NotifierProvider<CaptureDraftNotifier, CaptureDraft>(
        CaptureDraftNotifier.new);
```

- [ ] **Step 5: Write the details screen**

Create `lib/features/capture/screens/capture_details_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/health_observation.dart';
import '../../../shared/widgets/animal_photo.dart';
import '../../explore/explore_providers.dart';
import '../capture_providers.dart';

/// Screen 2 of 3: species, name, characteristics, observation.
///
/// One scrolling form rather than a wizard, so the whole ask is visible before
/// answering begins — PRD §11 lists these as four steps, but four screens for
/// something done one-handed in the street is punishing.
class CaptureDetailsScreen extends ConsumerWidget {
  const CaptureDetailsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(captureDraftProvider);
    final notifier = ref.read(captureDraftProvider.notifier);
    final speciesAsync = ref.watch(speciesByIdProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('About this spot'),
        backgroundColor: AppColors.background,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (draft.photoPath != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: AnimalPhoto(path: draft.photoPath!, fit: BoxFit.cover),
              ),
            ),
          const SizedBox(height: 24),

          Text('What is it?', style: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          switch (speciesAsync) {
            AsyncData(value: final byId) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in byId.values)
                    ChoiceChip(
                      label: Text(s.name),
                      selected: draft.speciesId == s.id,
                      onSelected: (_) => notifier.species(s.id),
                    ),
                ],
              ),
            AsyncError() => const Text('Species list unavailable'),
            _ => const Center(child: CircularProgressIndicator()),
          },
          const SizedBox(height: 24),

          Text('Give it a name', style: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          TextField(
            onChanged: notifier.name,
            decoration: InputDecoration(
              hintText: 'Bruno',
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 24),

          Text('Anything distinctive?', style: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w700)),
          Text('Optional — brown coat, bent left ear, blue collar',
              style: text.bodySmall?.copyWith(
                  color: AppColors.ink.withValues(alpha: 0.55))),
          const SizedBox(height: 8),
          TextField(
            onChanged: notifier.characteristics,
            maxLines: 2,
            decoration: InputDecoration(
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 24),

          Text('How did it look?', style: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final o in HealthObservation.values)
            RadioListTile<HealthObservation>(
              value: o,
              groupValue: draft.health,
              onChanged: (v) => v == null ? null : notifier.health(v),
              title: Text(o.label),
              contentPadding: EdgeInsets.zero,
            ),
          const SizedBox(height: 8),
          // Sits directly beneath the picker, where the claim is being made —
          // not on the next screen where it reads as boilerplate.
          Text(
            HealthObservation.disclaimer,
            style: text.bodySmall?.copyWith(
                color: AppColors.ink.withValues(alpha: 0.55),
                fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 28),

          FilledButton(
            onPressed:
                draft.isComplete ? () => context.push('/capture/confirm') : null,
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 6: Run the tests to verify they pass**

Run: `flutter test test/capture_details_test.dart`
Expected: PASS, 6 tests.

- [ ] **Step 7: Mutation-check the required-field guard**

Temporarily change `CaptureDraft.isComplete` to `=> true`.

Run: `flutter test test/capture_details_test.dart`
Expected: **FAIL** on "Continue is blocked until species, name and observation are set".

Restore and confirm green.

- [ ] **Step 8: Commit**

Run: `flutter analyze && flutter test`

```bash
git add -A
git commit -m "feat(capture): details form with species, name and §14 observation"
```

---

### Task 5: Camera screen, confirm screen, publish wiring

**Files:**
- Create: `lib/features/capture/screens/capture_camera_screen.dart`
- Create: `lib/features/capture/screens/capture_confirm_screen.dart`
- Modify: `lib/navigation/app_router.dart`
- Modify: `lib/features/explore/explore_screen.dart`
- Modify: `lib/main.dart`
- Create: `test/capture_publish_test.dart`

**Interfaces:**
- Consumes: everything from Tasks 1–4.
- Produces: routes `/capture`, `/capture/details`, `/capture/confirm` · `SpotButton` on Explore.

**Verify, do not edit, the redirect.** `authRedirect` already returns `null` for a signed-in, onboarded user at any path outside onboarding and pre-auth, so `/capture` is permitted without change. Confirm with a quick read of `app_router.dart`; if you find yourself editing `authRedirect`, stop — that is the guard, and Phase 1's constraint still applies.

- [ ] **Step 1: Write the failing test**

Create `test/capture_publish_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/capture/capture_providers.dart';
import 'package:spotly/features/capture/screens/capture_confirm_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/species.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/utils/approximate_location.dart';
import 'fakes/fake_animal_repository.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_location_service.dart';
import 'fakes/fake_photo_store.dart';

const _exact = GeoPoint(lat: 12.9716, lng: 77.5946);

final _user = SpotlyUser(
    id: 'u-1', displayName: 'Krishna', createdAt: DateTime(2026, 9, 1));

const _species = [
  Species(id: 's1', name: 'Street Dog', category: 'Mammal',
      rarity: RarityTier.common, icon: 'dog'),
];

late FakeAnimalRepository repo;
late FakePhotoStore photos;

Widget _screen() {
  repo = FakeAnimalRepository(species: _species);
  photos = FakePhotoStore();
  return ProviderScope(
    overrides: [
      animalRepositoryProvider.overrideWithValue(repo),
      photoStoreProvider.overrideWithValue(photos),
      authRepositoryProvider
          .overrideWithValue(FakeAuthRepository(initialUser: _user)),
      locationServiceProvider
          .overrideWithValue(FakeLocationService(granted: true, position: _exact)),
      captureDraftProvider.overrideWith(() => CaptureDraftNotifier(
            const CaptureDraft(
              photoPath: '/tmp/shot.jpg',
              speciesId: 's1',
              name: 'Bruno',
              health: HealthObservation.healthy,
            ),
          )),
    ],
    child: const MaterialApp(home: CaptureConfirmScreen()),
  );
}

void main() {
  testWidgets('publishing writes one animal and one sighting', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(repo.published, hasLength(1));
    expect(repo.published.single.animal.name, 'Bruno');
    expect(repo.published.single.sighting.userId, 'u-1');
    expect(repo.published.single.sighting.health, HealthObservation.healthy);
  });

  testWidgets('the photo is stored under the animal id', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(photos.saved, hasLength(1));
    expect(photos.saved.single.tempPath, '/tmp/shot.jpg');
    // The animal must point at the STORED path, not the temp one — otherwise
    // the photo vanishes the moment the OS clears its cache directory.
    expect(photos.saved.single.id, repo.published.single.animal.id);
    expect(repo.published.single.animal.photoUrl,
        '/fake/photos/${repo.published.single.animal.id}.jpg');
  });

  testWidgets('the exact position is never published', (tester) async {
    // PRD §25. The animal and its sighting must both carry the fuzzed point.
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    final published = repo.published.single;
    expect(published.animal.approxLocation, isNot(_exact));
    expect(published.sighting.location, isNot(_exact));
    expect(published.animal.approxLocation,
        approximate(_exact, published.animal.id));
  });

  testWidgets('publishing twice from one draft is not possible',
      (tester) async {
    // A double tap on a slow device must not create two animals.
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish'));
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(repo.published, hasLength(1));
  });
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/capture_publish_test.dart`
Expected: FAIL — `capture_confirm_screen.dart` does not exist.

- [ ] **Step 3: Write the camera screen**

Create `lib/features/capture/screens/capture_camera_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/camera/spotly_camera_view.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/animal_photo.dart';
import '../capture_providers.dart';

/// Screen 1 of 3: viewfinder, then the frozen shot with Retake / Use.
///
/// `SpotlyCameraView` is a `core/` widget; this file passes it a callback and
/// never imports `package:camera` itself.
class CaptureCameraScreen extends ConsumerStatefulWidget {
  const CaptureCameraScreen({super.key});

  @override
  ConsumerState<CaptureCameraScreen> createState() =>
      _CaptureCameraScreenState();
}

class _CaptureCameraScreenState extends ConsumerState<CaptureCameraScreen> {
  String? _shot;

  Future<void> _leave() async {
    final shot = _shot;
    if (shot != null) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Discard this spot?'),
          content: const Text(
              'The animal may not be here when you come back.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Discard')),
          ],
        ),
      );
      if (discard != true) return;
      // Delete the temp file. Otherwise every abandoned capture leaks
      // megabytes into app storage, invisibly and forever.
      await ref.read(photoStoreProvider).discard(shot);
    }
    ref.read(captureDraftProvider.notifier).reset();
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final shot = _shot;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: shot == null
            ? SpotlyCameraView(
                onCaptured: (path) => setState(() => _shot = path),
                onCancel: _leave,
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  AnimalPhoto(path: shot, fit: BoxFit.contain),
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 40,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        TextButton(
                          onPressed: () async {
                            await ref.read(photoStoreProvider).discard(shot);
                            if (mounted) setState(() => _shot = null);
                          },
                          child: const Text('Retake',
                              style: TextStyle(color: Colors.white)),
                        ),
                        FilledButton(
                          onPressed: () {
                            ref
                                .read(captureDraftProvider.notifier)
                                .photoTaken(shot);
                            context.push('/capture/details');
                          },
                          child: const Text('Use this photo'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
```

- [ ] **Step 4: Write the confirm screen**

Create `lib/features/capture/screens/capture_confirm_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/animal.dart';
import '../../../shared/models/sighting.dart';
import '../../../shared/utils/approximate_location.dart';
import '../../auth/auth_providers.dart';
import '../../explore/explore_providers.dart';
import '../capture_providers.dart';

/// Screen 3 of 3: confirm the approximate location and publish.
class CaptureConfirmScreen extends ConsumerStatefulWidget {
  const CaptureConfirmScreen({super.key});

  @override
  ConsumerState<CaptureConfirmScreen> createState() =>
      _CaptureConfirmScreenState();
}

class _CaptureConfirmScreenState extends ConsumerState<CaptureConfirmScreen> {
  bool _publishing = false;
  String? _error;

  Future<void> _publish() async {
    // Guarded, not just disabled: a double tap on a slow device would
    // otherwise create two animals from one photo.
    if (_publishing) return;
    setState(() {
      _publishing = true;
      _error = null;
    });

    try {
      final draft = ref.read(captureDraftProvider);
      final user = ref.read(authRepositoryProvider).currentUser;
      if (user == null) throw StateError('not signed in');

      final exact = await ref.read(locationServiceProvider).current() ??
          defaultCentre;

      final now = DateTime.now();
      final animalId = 'a-${now.microsecondsSinceEpoch}';

      // Fuzz once, use for both rows. The exact point is never written.
      final published = approximate(exact, animalId);

      final photoPath =
          await ref.read(photoStoreProvider).save(draft.photoPath!, animalId);

      await ref.read(animalRepositoryProvider).publish(
            animal: Animal(
              id: animalId,
              name: draft.name.trim(),
              speciesId: draft.speciesId!,
              photoUrl: photoPath,
              approxLocation: published,
              sightingCount: 1,
              lastSeenAt: now,
            ),
            sighting: Sighting(
              id: 'sig-${now.microsecondsSinceEpoch}',
              animalId: animalId,
              userId: user.id,
              photoPath: photoPath,
              location: published,
              health: draft.health!,
              note: draft.characteristics.trim().isEmpty
                  ? null
                  : draft.characteristics.trim(),
              observedAt: now,
            ),
          );

      ref.read(captureDraftProvider.notifier).reset();
      // The map reads from the database, so invalidating is what makes the
      // new animal appear without a restart.
      ref.invalidate(nearbyAnimalsProvider);

      if (mounted) context.go('/explore');
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Could not save this spot. Your photo is still here — try again.');
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Where you found it'),
        backgroundColor: AppColors.background,
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.location_on_outlined,
                size: 48, color: AppColors.primary),
            const SizedBox(height: 16),
            Text('Published roughly, not exactly',
                textAlign: TextAlign.center,
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              'Spotly shows this animal about ${approximateOffsetMetres.round()} '
              'metres from where you actually are, so your exact location is '
              'never shared.',
              textAlign: TextAlign.center,
              style: text.bodyMedium
                  ?.copyWith(color: AppColors.ink.withValues(alpha: 0.65)),
            ),
            const Spacer(),
            if (_error != null) ...[
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.error)),
              const SizedBox(height: 12),
            ],
            FilledButton(
              onPressed: _publishing ? null : _publish,
              child: _publishing
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Publish'),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 5: Add the routes**

In `lib/navigation/app_router.dart`, alongside the existing top-level routes (around line 85), add:

```dart
      GoRoute(path: '/capture', builder: (_, _) => const CaptureCameraScreen()),
      GoRoute(
          path: '/capture/details',
          builder: (_, _) => const CaptureDetailsScreen()),
      GoRoute(
          path: '/capture/confirm',
          builder: (_, _) => const CaptureConfirmScreen()),
```

plus their imports. **Do not touch `authRedirect`** — verify it already permits `/capture` and move on.

- [ ] **Step 6: Add the Spot button to Explore**

In `lib/features/explore/explore_screen.dart`, the recentre control currently sits at `bottom: 24 + padding.bottom`. Move it up and add the primary action below it:

```dart
              if (ref.watch(currentPositionProvider).value != null)
                Positioned(
                  right: 16,
                  bottom: 96 + MediaQuery.of(context).padding.bottom,
                  child: RecentreButton(
                    onPressed: () => ref.invalidate(mapCentreProvider),
                  ),
                ),
              // Capture is the primary action, so it takes the primary
              // position; recentre moves above it. The Google Maps
              // arrangement, for the same reason.
              Positioned(
                right: 16,
                bottom: 24 + MediaQuery.of(context).padding.bottom,
                child: FloatingActionButton(
                  onPressed: () => context.push('/capture'),
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  tooltip: 'Spot an animal',
                  child: const Icon(Icons.add_a_photo_outlined),
                ),
              ),
```

Add `import 'package:go_router/go_router.dart';`.

- [ ] **Step 7: Wire the photo store in main()**

In `lib/main.dart`, add the import and the override:

```dart
import 'core/camera/photo_store.dart';
```

```dart
      photoStoreProvider.overrideWithValue(const FilePhotoStore()),
```

- [ ] **Step 8: Run the tests to verify they pass**

Run: `flutter test test/capture_publish_test.dart`
Expected: PASS, 4 tests.

- [ ] **Step 9: Mutation-check the double-publish guard**

Temporarily delete the `if (_publishing) return;` line.

Run: `flutter test test/capture_publish_test.dart`
Expected: **FAIL** on "publishing twice from one draft is not possible".

Restore and confirm green.

- [ ] **Step 10: Commit**

Run: `flutter analyze && flutter test`
Expected: analyzer clean, everything green including the architecture guard.

```bash
git add -A
git commit -m "feat(capture): camera screen, confirm screen, publish and the Spot button"
```

---

### Task 6: Device verification

**Files:** `docs/screenshots/` only.

- [ ] **Step 1: Build and install**

```bash
flutter build apk --debug --dart-define-from-file=env.json
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb emu geo fix 77.5946 12.9716
adb shell am force-stop tech.spotly.spotly
adb shell am start -n tech.spotly.spotly/.MainActivity
```

- [ ] **Step 2: Walk the flow**

1. Tap the **＋** on Explore → camera opens (grant permission when asked)
2. Shutter → frozen shot → **Retake** works → shoot again → **Use this photo**
3. Details: pick a species, type a name, choose an observation
4. **Confirm the §14 disclaimer is visible on this screen**
5. Continue → Publish
6. The new animal appears on the map **with its species' rarity ring**
7. Tap it → the detail sheet shows **your photograph**, not the paw glyph

Step 7 is DoD #7 and the one that would otherwise ship broken and invisible.

- [ ] **Step 3: Check the stored photo was compressed**

```bash
adb shell "run-as tech.spotly.spotly ls -l app_flutter/photos"
```

Expected: a JPEG well under 1 MB. An uncompressed 12MP shot is ~4 MB; if the file is that big, compression silently fell back.

- [ ] **Step 4: Check the exact location was not stored**

```bash
adb shell "run-as tech.spotly.spotly sqlite3 app_flutter/spotly.sqlite 'select id, approx_lat, approx_lng from animals order by created_at desc limit 1;'"
adb shell "run-as tech.spotly.spotly sqlite3 app_flutter/spotly.sqlite 'select animal_id, lat, lng, health_observation from sightings order by created_at desc limit 1;'"
```

Expected: coordinates near but **not equal to** `12.9716, 77.5946`, and identical between the two rows. If either matches the mock fix exactly, the fuzzing was bypassed — that is a privacy defect, not a cosmetic one.

- [ ] **Step 5: Check abandonment cleans up**

Start a capture, take a photo, press back, choose **Discard**. Then:

```bash
adb shell "run-as tech.spotly.spotly ls app_flutter/photos"
```

Expected: no new file from the abandoned capture.

- [ ] **Step 6: If the emulator camera will not initialise**

Its virtual camera is a synthetic scene and `package:camera` is unreliable on it. If `SpotlyCameraView` shows the error state rather than a viewfinder:

- Do **not** report the phase green.
- Verify everything downstream by launching straight to `/capture/details` with a seeded draft, so the form, publish, fuzzing, storage and marker rendering are all still proven.
- State plainly in the report that camera initialisation itself was not verified on device, and that it needs a physical phone.

- [ ] **Step 7: Capture proof**

PowerShell on Windows — Git Bash rewrites `/sdcard/`, and `adb exec-out ... > file.png` corrupts the PNG.

```bash
adb shell screencap -p /sdcard/shot.png
adb pull /sdcard/shot.png docs/screenshots/12-capture-camera.png
adb shell rm /sdcard/shot.png
```

Capture: `12-capture-camera.png`, `13-capture-details.png`, `14-captured-on-map.png`.

- [ ] **Step 8: Final commit**

Run: `flutter analyze && flutter test`

```bash
git add -A
git commit -m "docs(capture): Phase 3 screenshots and device verification"
```

---

## Definition of Done (from the spec)

1. "+ Spot" on Explore opens the camera — *Task 6 Step 2.1*
2. A photo can be taken, reviewed, and retaken — *Task 6 Step 2.2*
3. Species, name and observation required; characteristics optional; Not sure always available — *Task 4*
4. The §14 disclaimer is on screen with the observation picker — *Task 4 Step 1, Task 6 Step 2.4*
5. Publishing writes one animal **and** one sighting — *Task 1, Task 5*
6. The new animal appears on the map with its rarity ring — *Task 6 Step 2.6*
7. **The captured photo renders on the marker and in the detail sheet** — *Task 1, Task 6 Step 2.7*
8. The stored coordinate is fuzzed; the exact position never persisted — *Task 2, Task 6 Step 4*
9. Abandoning deletes the temporary photo — *Task 5, Task 6 Step 5*
10. No file under `lib/features/` imports `camera` or `flutter_image_compress` — *Task 1 Step 15*
11. `flutter analyze` clean · tests green · no guard ban weakened — *every task*
12. APK builds, installs, runs — *Task 6 Step 1*

## Test count

74 existing + 7 (T1) + 7 (T2) + 2 (T3) + 6 (T4) + 4 (T5) = **100**.
