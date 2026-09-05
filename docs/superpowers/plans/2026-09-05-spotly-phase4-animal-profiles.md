# Spotly Phase 4 — Animal Cards Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn each animal into a collectible card with a real history — and make the sightings count stop lying.

**Architecture:** One `profile(animalId)` call on `AnimalRepository` returns everything the card needs, so no Drift reaches the feature layer and the card makes one round trip rather than four. `sightingCount` stops being a stored column and becomes a count of `sightings` rows. The Phase 0 seed gains sighting rows and invented discoverers, all marked so Phase 8 can never upload people who do not exist.

**Tech Stack:** Flutter · Drift 2.34.3 · Riverpod 3.4.2 · go_router 17.5.0. **No new dependencies** — the shimmer is a `Tween`.

**Spec:** `docs/superpowers/specs/2026-09-05-spotly-phase4-animal-profiles-design.md`

## Global Constraints

- **Rule 1 — Feature code must never import infrastructure or vendor packages.** Enforced by `test/architecture_test.dart`.
- **Rule 2 — No mocking framework.** Hand-written fakes in `test/fakes/`.
- **The guard may only be strengthened.** Phase 4 adds no bans; do not touch `test/architecture_test.dart`.
- **No new dependencies.**
- **Keep `dependency_overrides: path_provider_android: 2.2.17`.**
- **Palette:** primary `#22C55E` · secondary `#38BDF8` · discovery `#FACC15` · surface `#FFFFFF` · background `#F0FDF4` · ink `#0F1E17`, and `AppColors.rarity(tier)` for tier colour. Never a literal `Color(0x...)`.
- **The §14 disclaimer text is exact** wherever an observation is recorded: `Spotly observations are community observations and are not medical diagnoses.`
- **Every backfilled row carries a `seed-` id prefix.** That prefix is how Phase 8 will exclude invented data from sync. Nothing else distinguishes it.
- Builds use `--dart-define-from-file=env.json`.

---

## What already exists (read before assuming)

| Thing | Status |
|---|---|
| `sightings` table | `id, animalId, userId, photo?, lat, lng, healthObservation?, notes?, observedAt, createdAt`. Row class is `SightingRow` |
| `Sighting` domain model | Exists, Phase 3 shape: `id, animalId, userId, photoPath?, location, health, note?, observedAt` |
| `HealthObservation` | Enum with `label` and `disclaimer` |
| `AnimalRepository` | `nearby`, `byId`, `allSpecies`, `publish` |
| `Animal.sightingCount` | **Read in five places** — `_toModel`, `publish`, the seed, `capture_confirm_screen`, and `animal_detail_sheet`'s singular/plural label |
| `users` table | Written only by Phase 1's handover. The seed writes none |
| `FirstSignInHandover` | Reassigns **`animals.createdBy` only**. Five tests, one mutation-checked |
| `AnimalDetailSheet` | Draggable sheet with photo, name, species, rarity chip, two stats |
| `lib/features/animal/` | Does not exist yet |

### The ordering trap Task 2 must close

`seedIfEmpty` runs in `main()` **before sign-in**, attributing rows to `'u1'`. The handover later reassigns animals to the real user but **not sightings**:

```
startup      backfill writes sightings.userId = 'u1'
first login  handover rewrites animals.createdBy -> real user
             sightings.userId stays 'u1'          <-- a user row that never existed
```

Left alone, the card's "first discovered by" resolves to nothing. Task 2 extends the handover.

---

## File Structure

| Path | Responsibility | Task |
|---|---|---|
| `lib/shared/models/animal_profile.dart` | *create* — the aggregate, pure Dart | 1 |
| `lib/shared/repositories/animal_repository.dart` | *modify* — `profile()`, `confirmSighting()` | 1, 5 |
| `lib/core/database/drift_animal_repository.dart` | *modify* — implement both, derive the count | 1, 5 |
| `test/fakes/fake_animal_repository.dart` | *modify* | 1, 5 |
| `lib/core/database/seed_data.dart` | *modify* — backfill users and sightings | 2 |
| `lib/core/auth/first_signin_handover.dart` | *modify* — reassign `sightings.userId` | 2 |
| `lib/features/animal/animal_providers.dart` | *create* | 3 |
| `lib/features/animal/animal_card_screen.dart` | *create* | 3, 4, 5 |
| `lib/features/animal/widgets/rarity_header.dart` | *create* | 3 |
| `lib/features/animal/widgets/journey_timeline.dart` | *create* | 4 |
| `lib/features/animal/widgets/observation_bars.dart` | *create* | 4 |
| `lib/features/animal/widgets/confirm_sighting_sheet.dart` | *create* | 5 |
| `lib/features/explore/widgets/animal_detail_sheet.dart` | *modify* — "View profile" | 3 |
| `lib/navigation/app_router.dart` | *modify* — `/animal/:id` | 3 |

---

### Task 1: `AnimalProfile`, `profile()`, and the derived count

**Files:**
- Create: `lib/shared/models/animal_profile.dart`
- Modify: `lib/shared/repositories/animal_repository.dart`
- Modify: `lib/core/database/drift_animal_repository.dart`
- Modify: `test/fakes/fake_animal_repository.dart`
- Create: `test/animal_profile_test.dart`

**Interfaces:**
- Produces: `JourneyEntry({required Sighting sighting, required String observerName})` · `AnimalProfile({required Animal animal, Species? species, required List<JourneyEntry> journey, required int discovererCount, required Map<HealthObservation,int> observations, required List<String> characteristics})` with `sightingCount => journey.length`, `firstSpotted`, `firstDiscoverer` · `AnimalRepository.profile(String animalId)` returning `Future<AnimalProfile?>`.

- [ ] **Step 1: Write the failing test**

Create `test/animal_profile_test.dart`:

```dart
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';

Future<AppDatabase> _db() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  return db;
}

/// Adds a sighting directly, bypassing the repository, so these tests exercise
/// the read path in isolation from the write path.
Future<void> _addSighting(
  AppDatabase db, {
  required String id,
  required String animalId,
  required String userId,
  required DateTime at,
  HealthObservation health = HealthObservation.healthy,
  String? note,
}) async {
  await db
      .into(db.sightings)
      .insert(
        SightingsCompanion.insert(
          id: id,
          animalId: animalId,
          userId: userId,
          lat: 12.9,
          lng: 77.5,
          healthObservation: Value(health.name),
          notes: Value(note),
          observedAt: at,
          createdAt: at,
        ),
      );
}

Future<void> _addUser(AppDatabase db, String id, String name) async {
  await db
      .into(db.users)
      .insert(
        UsersCompanion.insert(
          id: id,
          displayName: name,
          createdAt: DateTime(2026, 8, 1),
        ),
      );
}

void main() {
  test('an unknown animal has no profile', () async {
    final db = await _db();
    expect(await DriftAnimalRepository(db).profile('nope'), isNull);
    await db.close();
  });

  test('the journey is ordered oldest first', () async {
    final db = await _db();
    await _addUser(db, 'u-a', 'Arun');
    await _addSighting(db,
        id: 's3', animalId: 'a1', userId: 'u-a', at: DateTime(2026, 8, 29));
    await _addSighting(db,
        id: 's1', animalId: 'a1', userId: 'u-a', at: DateTime(2026, 8, 23));
    await _addSighting(db,
        id: 's2', animalId: 'a1', userId: 'u-a', at: DateTime(2026, 8, 25));

    final profile = await DriftAnimalRepository(db).profile('a1');
    expect(profile!.journey.map((e) => e.sighting.id), ['s1', 's2', 's3']);

    await db.close();
  });

  test('counts distinct discoverers, not sightings', () async {
    // Three sightings by two people is "3 sightings, 2 discoverers".
    final db = await _db();
    await _addUser(db, 'u-a', 'Arun');
    await _addUser(db, 'u-p', 'Priya');
    await _addSighting(db,
        id: 's1', animalId: 'a1', userId: 'u-a', at: DateTime(2026, 8, 23));
    await _addSighting(db,
        id: 's2', animalId: 'a1', userId: 'u-p', at: DateTime(2026, 8, 25));
    await _addSighting(db,
        id: 's3', animalId: 'a1', userId: 'u-a', at: DateTime(2026, 8, 29));

    final profile = await DriftAnimalRepository(db).profile('a1');
    expect(profile!.sightingCount, 3);
    expect(profile.discovererCount, 2);

    await db.close();
  });

  test('first spotted is the earliest sighting and names its observer',
      () async {
    final db = await _db();
    await _addUser(db, 'u-a', 'Arun');
    await _addUser(db, 'u-p', 'Priya');
    await _addSighting(db,
        id: 's2', animalId: 'a1', userId: 'u-p', at: DateTime(2026, 8, 25));
    await _addSighting(db,
        id: 's1', animalId: 'a1', userId: 'u-a', at: DateTime(2026, 8, 23));

    final profile = await DriftAnimalRepository(db).profile('a1');
    expect(profile!.firstSpotted, DateTime(2026, 8, 23));
    expect(profile.firstDiscoverer, 'Arun');

    await db.close();
  });

  test('observations are counted per state', () async {
    final db = await _db();
    await _addUser(db, 'u-a', 'Arun');
    for (final (id, health) in [
      ('s1', HealthObservation.healthy),
      ('s2', HealthObservation.healthy),
      ('s3', HealthObservation.injured),
    ]) {
      await _addSighting(db,
          id: id, animalId: 'a1', userId: 'u-a',
          at: DateTime(2026, 8, 23), health: health);
    }

    final profile = await DriftAnimalRepository(db).profile('a1');
    expect(profile!.observations[HealthObservation.healthy], 2);
    expect(profile.observations[HealthObservation.injured], 1);
    expect(profile.observations[HealthObservation.needsAttention], 0,
        reason: 'every state is present, so the card can render a full row');

    await db.close();
  });

  test('a missing observer degrades to a placeholder, not a crash', () async {
    // sightings.userId has no foreign key, and Phase 1's handover history
    // means an id can outlive its user row. The card must still render.
    final db = await _db();
    await _addSighting(db,
        id: 's1', animalId: 'a1', userId: 'ghost', at: DateTime(2026, 8, 23));

    final profile = await DriftAnimalRepository(db).profile('a1');
    expect(profile!.journey.single.observerName, isNotEmpty);
    expect(profile.firstDiscoverer, isNotEmpty);

    await db.close();
  });

  test('characteristics come from the note, split on commas', () async {
    final db = await _db();
    await _addUser(db, 'u-a', 'Arun');
    await _addSighting(db,
        id: 's1', animalId: 'a1', userId: 'u-a', at: DateTime(2026, 8, 23),
        note: 'brown coat, bent left ear ,  blue collar ');

    final profile = await DriftAnimalRepository(db).profile('a1');
    expect(profile!.characteristics,
        ['brown coat', 'bent left ear', 'blue collar']);

    await db.close();
  });

  test('sightingCount agrees with the journey it is derived from', () async {
    // The bug this phase exists to kill: the seed wrote a count of 1-6 per
    // animal and never wrote a sighting, so profiles claimed a history they
    // did not have.
    final db = await _db();
    final repo = DriftAnimalRepository(db);

    for (final animal in await repo.nearby(
        centre: const GeoPoint(lat: 12.9716, lng: 77.5946),
        radiusMetres: 50000)) {
      final profile = await repo.profile(animal.id);
      expect(animal.sightingCount, profile!.journey.length,
          reason: '${animal.id} claims ${animal.sightingCount} sightings but '
              'has ${profile.journey.length} in its journey');
    }

    await db.close();
  });
}
```

The final test is the one that matters. It runs across **every** animal and will fail loudly until Task 2's backfill lands — which is exactly the signal wanted, because that inconsistency is the phase's reason for existing.

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/animal_profile_test.dart`
Expected: FAIL — `profile` is not defined on `DriftAnimalRepository`.

- [ ] **Step 3: Write the model**

Create `lib/shared/models/animal_profile.dart`:

```dart
import 'animal.dart';
import 'health_observation.dart';
import 'sighting.dart';
import 'species.dart';

/// One line of an animal's journey: a sighting plus who recorded it.
///
/// The observer's *name* rather than their id, because the card shows
/// "Aug 25 — Arun spotted Bruno" and resolving ids in the widget layer would
/// mean the card querying the database itself.
class JourneyEntry {
  final Sighting sighting;
  final String observerName;

  const JourneyEntry({required this.sighting, required this.observerName});
}

/// Everything the animal card needs, in one object.
///
/// Assembled by one `AnimalRepository.profile()` call rather than four
/// provider round-trips, so the card cannot render half-loaded.
class AnimalProfile {
  final Animal animal;
  final Species? species;

  /// Oldest first — the card reads top to bottom as a history.
  final List<JourneyEntry> journey;

  /// Distinct observers. Different from [sightingCount]: three sightings by
  /// two people is "3 sightings, 2 discoverers" (PRD §12).
  final int discovererCount;

  /// Every [HealthObservation] is present, including zeroes, so the card can
  /// render a complete row without deciding what a missing key means.
  final Map<HealthObservation, int> observations;

  /// Split from the discovery note on commas — see the Phase 4 spec.
  final List<String> characteristics;

  const AnimalProfile({
    required this.animal,
    required this.species,
    required this.journey,
    required this.discovererCount,
    required this.observations,
    required this.characteristics,
  });

  /// Derived, never stored. The stored column lied once already.
  int get sightingCount => journey.length;

  DateTime? get firstSpotted =>
      journey.isEmpty ? null : journey.first.sighting.observedAt;

  String? get firstDiscoverer =>
      journey.isEmpty ? null : journey.first.observerName;
}
```

- [ ] **Step 4: Add the method to the interface**

In `lib/shared/repositories/animal_repository.dart`, add the import and:

```dart
  /// Everything the animal card shows, in one call. Null when the animal does
  /// not exist.
  Future<AnimalProfile?> profile(String animalId);
```

- [ ] **Step 5: Implement it**

In `lib/core/database/drift_animal_repository.dart`:

```dart
  @override
  Future<AnimalProfile?> profile(String animalId) async {
    final row = await (_db.select(_db.animals)
          ..where((a) => a.id.equals(animalId)))
        .getSingleOrNull();
    if (row == null) return null;

    final sightings = await (_db.select(_db.sightings)
          ..where((s) => s.animalId.equals(animalId))
          ..orderBy([(s) => OrderingTerm.asc(s.observedAt)]))
        .get();

    // One query for every observer, not one per sighting.
    final names = {
      for (final u in await _db.select(_db.users).get()) u.id: u.displayName,
    };

    final journey = sightings
        .map((s) => JourneyEntry(
              sighting: _toSighting(s),
              // An id can outlive its user row — sightings.userId has no
              // foreign key, and Phase 1's handover rewrote ownership once
              // already. A missing name must not take the card down.
              observerName: names[s.userId] ?? 'Someone',
            ))
        .toList();

    // Every state present, including zeroes, so the card renders a full row.
    final observations = {for (final o in HealthObservation.values) o: 0};
    for (final s in sightings) {
      final o = _health(s.healthObservation);
      observations[o] = observations[o]! + 1;
    }

    Species? species;
    for (final sp in await allSpecies()) {
      if (sp.id == row.speciesId) species = sp;
    }

    return AnimalProfile(
      animal: _toModel(row, sightings.length),
      species: species,
      journey: journey,
      discovererCount: sightings.map((s) => s.userId).toSet().length,
      observations: observations,
      characteristics: _characteristics(sightings),
    );
  }

  /// PRD §12 shows characteristics as bullets; Phase 3 captured one free-text
  /// field hinted as "brown coat, bent left ear, blue collar". Splitting on
  /// commas reads exactly as §12 shows, from data that already exists.
  ///
  /// The discovery note, not the newest — characteristics describe the animal,
  /// and the first observer is the one who described it.
  static List<String> _characteristics(List<SightingRow> sightings) {
    for (final s in sightings) {
      final note = s.notes;
      if (note == null || note.trim().isEmpty) continue;
      return note
          .split(',')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList();
    }
    return const [];
  }

  /// `package:collection`'s `firstOrNull` would be the obvious tool here, but
  /// it is not a declared dependency and importing it directly trips
  /// `depend_on_referenced_packages` — the lint that already bit Phase 1.
  static HealthObservation _health(String? stored) {
    for (final v in HealthObservation.values) {
      if (v.name == stored) return v;
    }
    // A row written before §14's states settled, or by a future version.
    // `notSure` is the honest reading of "we do not know".
    return HealthObservation.notSure;
  }

  Sighting _toSighting(SightingRow r) => Sighting(
        id: r.id,
        animalId: r.animalId,
        userId: r.userId,
        photoPath: r.photo,
        location: GeoPoint(lat: r.lat, lng: r.lng),
        health: _health(r.healthObservation),
        note: r.notes,
        observedAt: r.observedAt,
      );
```

Add `import '../../shared/models/species.dart';` if the file does not already have it — it returns `Species` from `allSpecies()`, so it almost certainly does.

- [ ] **Step 6: Derive the count everywhere**

Change `_toModel` to take the count, and both readers to supply it:

```dart
  Animal _toModel(AnimalRow r, int sightingCount) => Animal(
        id: r.id,
        name: r.name,
        speciesId: r.speciesId,
        approxLocation: GeoPoint(lat: r.approxLat, lng: r.approxLng),
        photoUrl: r.primaryPhoto,
        sightingCount: sightingCount,
        lastSeenAt: r.lastSeenAt,
      );

  /// One grouped query for the whole map, rather than a count per animal.
  ///
  /// The stored `animals.sightingCount` column is no longer read: it claimed
  /// 100 sightings against 1 real row before this phase. It stays in the
  /// schema unread rather than forcing a migration for a dead value.
  Future<Map<String, int>> _sightingCounts() async {
    final counts = <String, int>{};
    for (final s in await _db.select(_db.sightings).get()) {
      counts[s.animalId] = (counts[s.animalId] ?? 0) + 1;
    }
    return counts;
  }
```

`nearby()` becomes:

```dart
    final rows = await _db.select(_db.animals).get();
    final counts = await _sightingCounts();
    return rows
        .map((r) => _toModel(r, counts[r.id] ?? 0))
        .where((a) => _metres(centre, a.approxLocation) <= radiusMetres)
        .toList();
```

`byId()` becomes:

```dart
    final r = await (_db.select(_db.animals)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (r == null) return null;
    final count = await (_db.select(_db.sightings)
          ..where((s) => s.animalId.equals(id)))
        .get();
    return _toModel(r, count.length);
```

And `publish()` **stops writing** `sightingCount` — drop the `sightingCount: Value(...)` line from `AnimalsCompanion.insert`. The column defaults to 0 and nothing reads it.

- [ ] **Step 7: Update the fake**

In `test/fakes/fake_animal_repository.dart`, add to both fakes:

```dart
  // FakeAnimalRepository — profiles supplied by the test.
  final profiles = <String, AnimalProfile>{};

  @override
  Future<AnimalProfile?> profile(String animalId) async => profiles[animalId];
```

```dart
  // ThrowingAnimalRepository
  @override
  Future<AnimalProfile?> profile(String animalId) async =>
      throw Exception('no database');
```

- [ ] **Step 8: Run the tests**

Run: `flutter test test/animal_profile_test.dart`
Expected: all pass.

**Corrected during execution.** The plan expected a red test here — "sightingCount agrees with the journey" — on the theory that the seeded count would still disagree. It does not, because Step 6 makes `nearby()` derive the count too, so the assertion compares two derived numbers and passes no matter what either one does. A tautology, not a check.

Replaced with two tests that compare the reported count against **raw sighting rows**, which is independent of the code path: "the map count is the number of sighting rows, not the stored column", and "byId reports the same count as the map does". Both were mutation-checked by reverting `_toModel` to read `r.sightingCount`; both fail.

The empty-journey problem the red test was meant to signal is real, and Task 2 still fixes it — it is caught there by "every seeded animal gets a journey".

- [ ] **Step 9: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(animal): AnimalProfile and a derived sightings count"
```

---

### Task 2: The backfill, and closing the handover gap

**Files:**
- Modify: `lib/core/database/seed_data.dart`
- Modify: `lib/core/auth/first_signin_handover.dart`
- Create: `test/seed_backfill_test.dart`
- Modify: `test/first_signin_handover_test.dart`

**Interfaces:**
- Consumes: `profile()` from Task 1.
- Produces: four seeded users (`seed-u-arun`, `seed-u-priya`, `seed-u-rahul`, `seed-u-meera`) and `seed-sig-*` sighting rows; `FirstSignInHandover` also reassigns `sightings.userId`.

**Phase 1's five handover tests must stay green,** including the mutation-checked idempotency case. That is what they were written for.

- [ ] **Step 1: Write the failing tests**

Create `test/seed_backfill_test.dart`:

```dart
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/geo_point.dart';

void main() {
  test('every seeded animal gets a journey', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    final repo = DriftAnimalRepository(db);

    for (final a in await repo.nearby(
        centre: const GeoPoint(lat: 12.9716, lng: 77.5946),
        radiusMetres: 50000)) {
      final p = await repo.profile(a.id);
      expect(p!.journey, isNotEmpty, reason: '${a.id} has no sightings');
    }

    await db.close();
  });

  test('seeded discoverers exist as user rows', () async {
    // Otherwise the card shows "Someone" for every backfilled sighting.
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);

    final users = await db.select(db.users).get();
    expect(users.length, greaterThanOrEqualTo(4));
    expect(users.every((u) => u.displayName.trim().isNotEmpty), isTrue);

    await db.close();
  });

  test('every backfilled row is identifiable as seed data', () async {
    // Phase 8 must never upload invented people to Supabase. The id prefix is
    // the only thing that will distinguish them.
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);

    final sightings = await db.select(db.sightings).get();
    expect(sightings, isNotEmpty);
    expect(sightings.every((s) => s.id.startsWith('seed-')), isTrue);

    final seedUsers =
        (await db.select(db.users).get()).where((u) => u.id.startsWith('seed-'));
    expect(seedUsers.length, greaterThanOrEqualTo(4));

    await db.close();
  });

  test('the backfill is recorded in sync_state', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);

    final rows = await db.select(db.syncState).get();
    expect(rows.map((r) => r.entity), contains('seed_backfill'));

    await db.close();
  });

  test('seeding twice does not double the journeys', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    final before = (await db.select(db.sightings).get()).length;

    await seedIfEmpty(db);
    final after = (await db.select(db.sightings).get()).length;

    expect(after, before);
    await db.close();
  });

  test('the backfill is deterministic', () async {
    // Two fresh databases must produce identical histories, or a screenshot
    // taken today will not match the app tomorrow.
    Future<List<String>> fingerprint() async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await seedIfEmpty(db);
      final rows = await db.select(db.sightings).get();
      final out = rows
          .map((s) => '${s.id}|${s.animalId}|${s.userId}|'
              '${s.observedAt.toIso8601String()}|${s.healthObservation}')
          .toList()
        ..sort();
      await db.close();
      return out;
    }

    expect(await fingerprint(), await fingerprint());
  });
}
```

Add to `test/first_signin_handover_test.dart`:

```dart
  test('the handover also reassigns seeded sightings', () async {
    // seedIfEmpty runs before sign-in, so backfilled sightings are attributed
    // to 'u1'. Reassigning animals but not sightings would leave the card's
    // "first discovered by" pointing at a user row that never existed.
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final orphaned = await (db.select(db.sightings)
          ..where((s) => s.userId.equals(FirstSignInHandover.seedOwnerId)))
        .get();
    expect(orphaned, isEmpty);

    await db.close();
  });
```

- [ ] **Step 2: Run them to verify they fail**

Run: `flutter test test/seed_backfill_test.dart test/first_signin_handover_test.dart`
Expected: the backfill tests FAIL (no sightings are seeded); the new handover test FAILS; **the five existing handover tests still pass.**

- [ ] **Step 3: Write the backfill**

In `lib/core/database/seed_data.dart`, add the discoverers above `seedIfEmpty`:

```dart
/// Invented discoverers, so an animal's journey reads like PRD §17's
/// "Bruno's Journey" rather than a single line.
///
/// The `seed-` prefix is load-bearing: it is how Phase 8 will exclude
/// invented people from sync. Nothing else marks them.
const _seedUsers = [
  ('seed-u-arun', 'Arun'),
  ('seed-u-priya', 'Priya'),
  ('seed-u-rahul', 'Rahul'),
  ('seed-u-meera', 'Meera'),
];
```

Then, inside `seedIfEmpty` after the animal batch, add the sighting backfill:

```dart
  await db.batch((b) {
    for (final (id, name) in _seedUsers) {
      b.insert(
        db.users,
        UsersCompanion.insert(id: id, displayName: name, createdAt: now),
      );
    }
  });

  // A journey per animal. The first sighting is the discovery itself,
  // attributed to the animal's creator; the rest are other people finding it
  // later. Weighted toward healthy so the observation bars are not uniformly
  // alarming.
  const weightedHealth = [
    'healthy', 'healthy', 'healthy', 'healthy',
    'needsAttention', 'injured', 'notSure',
  ];

  await db.batch((b) {
    for (var i = 0; i < 30; i++) {
      final animalId = 'a${i + 1}';
      final total = 1 + rnd.nextInt(6);

      for (var n = 0; n < total; n++) {
        final observedAt = now.subtract(Duration(days: (total - n) * 3));
        b.insert(
          db.sightings,
          SightingsCompanion.insert(
            id: 'seed-sig-$animalId-$n',
            animalId: animalId,
            // The first is the discovery. 'u1' is the placeholder Phase 1's
            // handover reassigns to the real user on first sign-in — which is
            // why that handover had to learn about sightings.
            userId: n == 0
                ? 'u1'
                : _seedUsers[rnd.nextInt(_seedUsers.length)].$1,
            lat: 12.9716 + (rnd.nextDouble() - 0.5) * 0.09,
            lng: 77.5946 + (rnd.nextDouble() - 0.5) * 0.09,
            healthObservation:
                Value(weightedHealth[rnd.nextInt(weightedHealth.length)]),
            notes: n == 0 ? const Value('brown coat, alert eyes') : const Value.absent(),
            observedAt: observedAt,
            createdAt: observedAt,
          ),
        );
      }
    }
  });

  await db
      .into(db.syncState)
      .insertOnConflictUpdate(
        SyncStateCompanion.insert(
          entity: 'seed_backfill',
          lastSyncedAt: Value(DateTime.now()),
        ),
      );
```

**Two things to get right.** The `total` here must be generated from the same `rnd` sequence that produced the animals' `sightingCount`, or the two disagree and Task 1's final test stays red. Simplest correct approach: capture each animal's count while inserting animals into a local `List<int>`, then reuse it here rather than drawing new numbers.

Second: this block sits **after** the `existingAnimals.isNotEmpty` early return, so it does not re-run on every launch. That is what makes "seeding twice does not double the journeys" pass.

- [ ] **Step 4: Extend the handover**

In `lib/core/auth/first_signin_handover.dart`, inside the existing transaction, directly after the animals update:

```dart
      // Sightings are seeded data too. `seedIfEmpty` runs before anyone signs
      // in, so the backfilled discovery of each animal is attributed to the
      // placeholder owner. Reassigning animals but not sightings would leave
      // the card's "first discovered by" pointing at a user row that never
      // existed.
      await (_db.update(_db.sightings)
            ..where((s) => s.userId.equals(seedOwnerId)))
          .write(SightingsCompanion(userId: Value(user.id)));
```

Update the class doc comment to say it reassigns both.

- [ ] **Step 5: Run everything**

Run: `flutter test`
Expected: all green, including all six handover tests.

"every seeded animal gets a journey" is the one that was failing; if it still fails, the backfill is not running — check it sits after the early return but is actually reached on a fresh database.

- [ ] **Step 6: Mutation-check the seed marking**

Phase 8's safety depends on the `seed-` prefix. Prove the test catches its absence.

Temporarily change `'seed-sig-$animalId-$n'` to `'sig-$animalId-$n'`.

Run: `flutter test test/seed_backfill_test.dart`
Expected: **FAIL** on "every backfilled row is identifiable as seed data".

Restore and confirm green.

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(animal): backfill seeded journeys, and teach the handover about sightings"
```

---

### Task 3: The card — route, rarity header, stats, characteristics

**Files:**
- Create: `lib/features/animal/animal_providers.dart`
- Create: `lib/features/animal/animal_card_screen.dart`
- Create: `lib/features/animal/widgets/rarity_header.dart`
- Modify: `lib/features/explore/widgets/animal_detail_sheet.dart`
- Modify: `lib/navigation/app_router.dart`
- Create: `test/animal_card_screen_test.dart`

**Interfaces:**
- Consumes: `AnimalProfile` and `profile()` from Task 1.
- Produces: `animalProfileProvider` (a `FutureProvider.family<AnimalProfile?, String>`) · route `/animal/:id` · `RarityHeader`.

**Rule 1 applies here.** Nothing under `lib/features/animal/` may import `package:drift`, `package:supabase_flutter`, `package:geolocator` or `package:flutter_map`. The card reads `AnimalProfile`, which is pure Dart.

- [ ] **Step 1: Write the failing test**

Create `test/animal_card_screen_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/animal/animal_card_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/animal_profile.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/models/species.dart';

import 'fakes/fake_animal_repository.dart';

// `photoUrl` is a non-nullable String on Animal, and the asset does not exist
// on disk — AnimalPhoto's fallback carries the design, which is exactly the
// path these tests should exercise.
final _bruno = Animal(
  id: 'a1',
  name: 'Bruno',
  speciesId: 's1',
  photoUrl: 'assets/mock/bruno.jpg',
  approxLocation: const GeoPoint(lat: 12.97, lng: 77.59),
  sightingCount: 2,
  lastSeenAt: DateTime(2026, 8, 29),
);

const _streetDog = Species(
  id: 's1',
  name: 'Street Dog',
  category: 'Dogs',
  rarity: RarityTier.common,
  icon: '🐕',
);

Sighting _sighting(String id, DateTime at, HealthObservation health) => Sighting(
  id: id,
  animalId: 'a1',
  userId: 'u-a',
  photoPath: null,
  location: const GeoPoint(lat: 12.97, lng: 77.59),
  health: health,
  note: null,
  observedAt: at,
);

AnimalProfile _profile({
  Species? species = _streetDog,
  List<String> characteristics = const ['Brown coat', 'Bent left ear'],
  List<JourneyEntry>? journey,
}) => AnimalProfile(
  animal: _bruno,
  species: species,
  journey:
      journey ??
      [
        JourneyEntry(
          sighting: _sighting(
            's1',
            DateTime(2026, 8, 23),
            HealthObservation.healthy,
          ),
          observerName: 'Krishna',
        ),
        JourneyEntry(
          sighting: _sighting(
            's2',
            DateTime(2026, 8, 25),
            HealthObservation.healthy,
          ),
          observerName: 'Arun',
        ),
      ],
  discovererCount: 2,
  observations: const {
    HealthObservation.healthy: 2,
    HealthObservation.needsAttention: 0,
    HealthObservation.injured: 0,
    HealthObservation.notSure: 0,
  },
  characteristics: characteristics,
);

Widget _app(AnimalProfile? profile) {
  final repo = FakeAnimalRepository(animals: [_bruno], species: [_streetDog]);
  if (profile != null) repo.profiles['a1'] = profile;
  return ProviderScope(
    overrides: [animalRepositoryProvider.overrideWithValue(repo)],
    child: const MaterialApp(home: AnimalCardScreen(animalId: 'a1')),
  );
}

void main() {
  testWidgets('shows name, species and rarity', (tester) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('Street Dog'), findsOneWidget);
    expect(find.text('COMMON'), findsOneWidget);
  });

  testWidgets('the stats row reads sightings, discoverers and first spotted', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    expect(find.text('Sightings'), findsOneWidget);
    expect(find.text('Discoverers'), findsOneWidget);
    expect(find.text('First spotted'), findsOneWidget);
    expect(find.text('23 Aug'), findsOneWidget);
  });

  testWidgets('characteristics render as bullets', (tester) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    expect(find.text('Brown coat'), findsOneWidget);
    expect(find.text('Bent left ear'), findsOneWidget);
  });

  testWidgets('an animal with no note omits the characteristics block', (
    tester,
  ) async {
    // An empty heading over nothing is worse than no heading at all.
    await tester.pumpWidget(_app(_profile(characteristics: const [])));
    await tester.pumpAndSettle();

    expect(find.text('Characteristics'), findsNothing);
  });

  testWidgets('an unknown species does not take the card down', (tester) async {
    // `species` is nullable on the profile, and a seeded speciesId could be
    // dropped by a later migration.
    await tester.pumpWidget(_app(_profile(species: null)));
    await tester.pumpAndSettle();

    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('Species unknown'), findsOneWidget);
  });

  testWidgets('a missing animal shows a message, not a spinner forever', (
    tester,
  ) async {
    await tester.pumpWidget(_app(null));
    await tester.pumpAndSettle();

    expect(find.textContaining('find this animal'), findsOneWidget);
  });

  testWidgets('a repository failure shows an error, not a blank card', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animalRepositoryProvider.overrideWithValue(
            ThrowingAnimalRepository(),
          ),
        ],
        child: const MaterialApp(home: AnimalCardScreen(animalId: 'a1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not load'), findsOneWidget);
  });
}
```

`Species` takes `id, name, category, rarity, icon` — all required. `Animal.photoUrl` is a non-nullable `String`. Both were read from the source, not assumed.

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/animal_card_screen_test.dart`
Expected: FAIL — `animal_card_screen.dart` does not exist.

- [ ] **Step 3: The provider**

Create `lib/features/animal/animal_providers.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/animal_profile.dart';
import '../explore/explore_providers.dart';

/// One animal's full card, by id.
///
/// A family rather than a plain provider because Phase 5's Discoveries grid
/// opens cards for many animals, and each needs its own cache entry.
///
/// Reuses `animalRepositoryProvider` from Explore rather than declaring a
/// second one: two providers for one repository means two overrides in
/// `main()` and, eventually, one of them forgotten.
final animalProfileProvider = FutureProvider.family<AnimalProfile?, String>((
  ref,
  animalId,
) {
  return ref.watch(animalRepositoryProvider).profile(animalId);
});
```

- [ ] **Step 4: The rarity header**

Create `lib/features/animal/widgets/rarity_header.dart`:

```dart
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/rarity_tier.dart';
import '../../../shared/widgets/animal_photo.dart';

const _tierNames = {
  RarityTier.common: 'COMMON',
  RarityTier.uncommon: 'UNCOMMON',
  RarityTier.rare: 'RARE',
  RarityTier.epic: 'EPIC',
  RarityTier.legendary: 'LEGENDARY',
};

/// The top of the card: photo, name, species, tier badge.
///
/// Treatment escalates with the tier — flat for common and uncommon, a glow
/// from rare, an animated shimmer at legendary. Phase 0 specified this and
/// nothing has used it yet; a legendary loris should look different from a
/// street dog before you read a word.
///
/// A [StatefulWidget] rather than an implicit animation because the shimmer's
/// ticker must be disposed with the route. An always-running animation on a
/// screen left open is how a phone gets warm.
class RarityHeader extends StatefulWidget {
  final String name;
  final String speciesName;
  final RarityTier? tier;

  /// Non-nullable, matching `AnimalPhoto.path` and `Animal.photoUrl`. A
  /// missing file is handled by the fallback, not by a null.
  final String photoPath;

  const RarityHeader({
    super.key,
    required this.name,
    required this.speciesName,
    required this.tier,
    required this.photoPath,
  });

  @override
  State<RarityHeader> createState() => _RarityHeaderState();
}

class _RarityHeaderState extends State<RarityHeader>
    with SingleTickerProviderStateMixin {
  AnimationController? _shimmer;

  bool get _isLegendary => widget.tier == RarityTier.legendary;
  bool get _glows =>
      widget.tier == RarityTier.rare ||
      widget.tier == RarityTier.epic ||
      _isLegendary;

  @override
  void initState() {
    super.initState();
    // Only legendaries get a ticker at all. Creating one per card and leaving
    // it stopped would still cost a frame callback for every card in Phase
    // 5's grid.
    if (_isLegendary) {
      _shimmer = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2600),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _shimmer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tier = widget.tier;
    final color = tier == null ? AppColors.primary : AppColors.rarity(tier);

    final content = Column(
      children: [
        Container(
          width: 148,
          height: 148,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 4),
            boxShadow: _glows
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.45),
                      blurRadius: 34,
                      spreadRadius: 4,
                    ),
                  ]
                : null,
          ),
          child: ClipOval(
            child: AnimalPhoto(
              path: widget.photoPath,
              fit: BoxFit.cover,
              fallback: () => ColoredBox(
                color: color.withValues(alpha: 0.18),
                child: Icon(Icons.pets, color: color, size: 56),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          widget.name,
          textAlign: TextAlign.center,
          style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          widget.speciesName,
          style: text.bodyMedium?.copyWith(
            color: AppColors.ink.withValues(alpha: 0.6),
          ),
        ),
        if (tier != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: color.withValues(alpha: 0.5)),
            ),
            child: Text(
              _tierNames[tier]!,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 1.4,
              ),
            ),
          ),
        ],
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 72, 24, 28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.22), AppColors.surface],
        ),
      ),
      child: _isLegendary
          ? AnimatedBuilder(
              animation: _shimmer!,
              // The subtree is built once and reused for every frame of the
              // animation; only the shader moves.
              child: content,
              builder: (context, child) => ShaderMask(
                blendMode: BlendMode.srcATop,
                shaderCallback: (bounds) {
                  final t = _shimmer!.value * 2 - 0.5;
                  return LinearGradient(
                    begin: Alignment(t - 0.6, -1),
                    end: Alignment(t + 0.6, 1),
                    colors: [
                      Colors.white.withValues(alpha: 0),
                      Colors.white.withValues(alpha: 0.55),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ).createShader(bounds);
                },
                child: child,
              ),
            )
          : content,
    );
  }
}
```

The `72` top padding clears the transparent app bar the card extends behind. If `FontFeature` is unused here after all, drop the `dart:ui` import — the analyzer will say so.

- [ ] **Step 5: The card screen**

Create `lib/features/animal/animal_card_screen.dart`:

```dart
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/models/animal_profile.dart';
import 'animal_providers.dart';
import 'widgets/rarity_header.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `23 Aug`. Top-level so Task 4's timeline formats dates identically without
/// the card passing a closure it also has to keep in sync.
String formatDay(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// One animal as a collectible card.
///
/// A route of its own, keyed by id, rather than a taller bottom sheet — so
/// Phase 5's Discoveries grid opens the same screen without refactoring it,
/// and so it is deep-linkable.
class AnimalCardScreen extends ConsumerWidget {
  final String animalId;
  const AnimalCardScreen({super.key, required this.animalId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(animalProfileProvider(animalId));

    return Scaffold(
      backgroundColor: AppColors.background,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.ink,
      ),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const _Message('Could not load this animal.'),
        data: (p) => p == null
            ? const _Message("We couldn't find this animal.")
            : _Card(profile: p),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String text;
  const _Message(this.text);

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

class _Card extends StatelessWidget {
  final AnimalProfile profile;
  const _Card({required this.profile});

  @override
  Widget build(BuildContext context) {
    final first = profile.firstSpotted;

    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        RarityHeader(
          name: profile.animal.name,
          speciesName: profile.species?.name ?? 'Species unknown',
          tier: profile.species?.rarity,
          photoPath: profile.animal.photoUrl,
        ),
        _Section(
          child: Row(
            children: [
              Expanded(
                child: _Stat(
                  value: '${profile.sightingCount}',
                  label: 'Sightings',
                ),
              ),
              Expanded(
                child: _Stat(
                  value: '${profile.discovererCount}',
                  label: 'Discoverers',
                ),
              ),
              Expanded(
                child: _Stat(
                  value: first == null ? '—' : formatDay(first),
                  label: 'First spotted',
                ),
              ),
            ],
          ),
        ),
        if (profile.characteristics.isNotEmpty)
          _Section(
            title: 'CHARACTERISTICS',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in profile.characteristics) _Bullet(text: c),
              ],
            ),
          ),
      ],
    );
  }
}

/// A titled block on the card. Every section shares one padding and
/// separation treatment, so adding Task 4's timeline is not a fresh decision
/// about spacing.
class _Section extends StatelessWidget {
  final String? title;
  final Widget child;
  const _Section({this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.surface,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                letterSpacing: 1.1,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        value,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 20,
          // Tabular figures so the row does not jitter as counts change
          // width — the same reason the detail sheet uses them.
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 4),
      Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: AppColors.ink.withValues(alpha: 0.55),
        ),
      ),
    ],
  );
}

class _Bullet extends StatelessWidget {
  final String text;
  const _Bullet({required this.text});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(text, style: const TextStyle(fontSize: 13)),
  );
}
```

The section title is `CHARACTERISTICS`, so the "omits the block" test asserting `find.text('Characteristics')` will pass vacuously. **Change that test to `find.text('CHARACTERISTICS')`** — and check it fails when the `if` guard is removed, or it is testing nothing.

- [ ] **Step 6: The route**

In `lib/navigation/app_router.dart`, add
`import '../features/animal/animal_card_screen.dart';` and, beside the capture routes:

```dart
      // Outside the shell, so the card covers the bottom nav — it is a
      // full-screen card, not a fifth tab.
      GoRoute(
        path: '/animal/:id',
        builder: (_, state) =>
            AnimalCardScreen(animalId: state.pathParameters['id']!),
      ),
```

`authRedirect` already returns null for any signed-in, onboarded path outside onboarding and pre-auth, so `/animal/:id` needs no redirect change. Read it to confirm; do not edit it.

- [ ] **Step 7: The way in**

In `lib/features/explore/widgets/animal_detail_sheet.dart`, after the stats `Row`:

```dart
          const SizedBox(height: 20),
          FilledButton.tonal(
            onPressed: () {
              // Pop the sheet first: leaving it on the stack means returning
              // from the card lands on a sheet showing stale counts.
              Navigator.of(context).pop();
              GoRouter.of(context).push('/animal/${animal.id}');
            },
            child: const Text('View profile'),
          ),
```

with `import 'package:go_router/go_router.dart';`.

- [ ] **Step 8: Confirm the fake**

Task 1 added `profiles` to `FakeAnimalRepository`. Confirm it is a public `final profiles = <String, AnimalProfile>{};` so this test can populate it.

- [ ] **Step 9: Run everything**

Run: `flutter test`
Expected: all green — including `test/architecture_test.dart`, which fails if any new file under `lib/features/` imports Drift.

Also re-run `test/animal_detail_sheet_test.dart`: the sheet gained a button, and a test that counts its children will notice.

- [ ] **Step 10: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(animal): the card — route, rarity header, stats, characteristics"
```

---

### Task 4: Journey timeline and observation bars

**Files:**
- Create: `lib/features/animal/widgets/journey_timeline.dart`
- Create: `lib/features/animal/widgets/observation_bars.dart`
- Modify: `lib/features/animal/animal_card_screen.dart`
- Modify: `test/animal_card_screen_test.dart`
- Possibly modify: `lib/core/theme/app_colors.dart`

**Interfaces:**
- Consumes: `AnimalProfile.journey`, `AnimalProfile.observations`, `formatDay`.

- [ ] **Step 1: Write the failing tests**

Add to `test/animal_card_screen_test.dart`:

```dart
  testWidgets('the journey reads oldest first, with observer names', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    expect(find.text("BRUNO'S JOURNEY"), findsOneWidget);
    expect(find.textContaining('Krishna'), findsOneWidget);
    expect(find.textContaining('Arun'), findsOneWidget);

    // Order, not merely presence: the timeline is a history.
    final krishna = tester.getTopLeft(find.textContaining('Krishna')).dy;
    final arun = tester.getTopLeft(find.textContaining('Arun')).dy;
    expect(krishna, lessThan(arun));
  });

  testWidgets('observation counts render per state', (tester) async {
    await tester.pumpWidget(
      _app(
        AnimalProfile(
          animal: _bruno,
          species: _streetDog,
          journey: [
            JourneyEntry(
              sighting: _sighting(
                's1',
                DateTime(2026, 8, 23),
                HealthObservation.healthy,
              ),
              observerName: 'Krishna',
            ),
          ],
          discovererCount: 1,
          observations: const {
            HealthObservation.healthy: 8,
            HealthObservation.needsAttention: 7,
            HealthObservation.injured: 6,
            HealthObservation.notSure: 5,
          },
          characteristics: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Values chosen not to collide with the stats row above, so each match is
    // unambiguously the bar it belongs to.
    for (final n in ['8', '7', '6', '5']) {
      expect(find.text(n), findsOneWidget);
    }
  });

  testWidgets('the disclaimer appears wherever health is shown', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_profile()));
    await tester.pumpAndSettle();

    expect(find.text(HealthObservation.disclaimer), findsOneWidget);
  });

  testWidgets('an animal with no sightings shows a prompt, not an empty box', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_profile(journey: const [])));
    await tester.pumpAndSettle();

    expect(find.textContaining('No sightings yet'), findsOneWidget);
  });
```

The disclaimer test asserts against `HealthObservation.disclaimer` rather than a copied string, so the widget and the §14 text cannot drift apart.

- [ ] **Step 2: Run them to verify they fail**

Run: `flutter test test/animal_card_screen_test.dart`
Expected: FAIL on all four — the card has no journey or observations yet.

- [ ] **Step 3: Extend the palette**

`AppColors` today defines `primary`, `secondary`, `discovery`, `surface`, `background`, `ink`, and `rarity(tier)` — checked, not assumed. It has nothing for an injury or an unknown, and the bars need both. Task 5's error text needs the first as well.

Add to `lib/core/theme/app_colors.dart`:

```dart
  /// A visible injury, and the error state that shares its weight. Red is the
  /// only reading of it, and §14's states need to be distinguishable at a
  /// glance in a bar chart.
  static const injured = Color(0xFFEF4444);

  /// "Not sure" — deliberately grey, so an unknown never reads as a verdict.
  static const unknown = Color(0xFF94A3B8);
```

A literal `Color(0x...)` inside a widget violates the palette constraint, and finding it later means knowing it is there.

- [ ] **Step 4: The observation bars**

Create `lib/features/animal/widgets/observation_bars.dart`:

```dart
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/health_observation.dart';

/// What the community has observed about this animal's health.
///
/// Proportional bars rather than a pie: with four states and often a single
/// sighting, a pie chart of one slice communicates nothing.
class ObservationBars extends StatelessWidget {
  final Map<HealthObservation, int> counts;
  const ObservationBars({super.key, required this.counts});

  static const _colors = {
    HealthObservation.healthy: AppColors.primary,
    HealthObservation.needsAttention: AppColors.discovery,
    HealthObservation.injured: AppColors.injured,
    HealthObservation.notSure: AppColors.unknown,
  };

  @override
  Widget build(BuildContext context) {
    final total = counts.values.fold(0, (a, b) => a + b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final state in HealthObservation.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                // 150, and two lines allowed: §14's longest label is
                // "Looks weak / needs attention", which ellipsises to
                // nonsense in anything narrower.
                SizedBox(
                  width: 150,
                  child: Text(
                    state.label,
                    style: const TextStyle(fontSize: 13, height: 1.2),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      // Guarding `total`, not the count: 0/0 is NaN, which
                      // paints nothing and logs nothing.
                      value: total == 0 ? 0 : (counts[state] ?? 0) / total,
                      minHeight: 8,
                      backgroundColor: AppColors.background,
                      valueColor: AlwaysStoppedAnimation(_colors[state]!),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 22,
                  child: Text(
                    '${counts[state] ?? 0}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        // §14, verbatim. These are community observations, and the card must
        // never read as a veterinary opinion.
        Text(
          HealthObservation.disclaimer,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.35,
            color: AppColors.ink.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }
}
```

- [ ] **Step 5: The timeline**

Create `lib/features/animal/widgets/journey_timeline.dart`:

```dart
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/animal_profile.dart';

/// The animal's history, oldest first — PRD §17's "Bruno's Journey".
///
/// A hand-drawn rail rather than a package: it is a column with a line down
/// the left side, and a dependency for that is a dependency to maintain.
class JourneyTimeline extends StatelessWidget {
  final List<JourneyEntry> journey;
  final String animalName;
  final String Function(DateTime) formatDate;

  const JourneyTimeline({
    super.key,
    required this.journey,
    required this.animalName,
    required this.formatDate,
  });

  @override
  Widget build(BuildContext context) {
    if (journey.isEmpty) {
      return Text(
        'No sightings yet. Be the first to spot $animalName.',
        style: TextStyle(
          fontSize: 13,
          color: AppColors.ink.withValues(alpha: 0.55),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < journey.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(top: 5),
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      // The last entry has nothing below it, so it gets no
                      // rail — otherwise the line dangles past the final dot.
                      if (i != journey.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            color: AppColors.primary.withValues(alpha: 0.25),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: i == journey.length - 1 ? 0 : 18,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${formatDate(journey[i].sighting.observedAt)} — '
                          '${journey[i].observerName} '
                          '${i == 0 ? 'found' : 'spotted'} $animalName',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          journey[i].sighting.health.label,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.ink.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
```

- [ ] **Step 6: Add both sections to the card**

In `_Card.build`, after the characteristics section:

```dart
        _Section(
          title: 'COMMUNITY OBSERVATIONS',
          child: ObservationBars(counts: profile.observations),
        ),
        _Section(
          title: "${profile.animal.name.toUpperCase()}'S JOURNEY",
          child: JourneyTimeline(
            journey: profile.journey,
            animalName: profile.animal.name,
            formatDate: formatDay,
          ),
        ),
```

with both widget imports.

- [ ] **Step 7: Run the tests**

Run: `flutter test test/animal_card_screen_test.dart`
Expected: green.

If Task 3's stats assertions now match text inside the bars, tighten them with `find.descendant` rather than deleting them.

- [ ] **Step 8: Mutation-check the ordering assertion**

The journey's order is the whole point of the widget, so prove the test would notice it reversed.

Temporarily change the card to `journey: profile.journey.reversed.toList()`.

Run: `flutter test test/animal_card_screen_test.dart`
Expected: **FAIL** on "the journey reads oldest first".

Restore and confirm green.

- [ ] **Step 9: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(animal): journey timeline and community observation bars"
```

---

### Task 5: "I Found This" — the confirmation

**Files:**
- Modify: `lib/shared/repositories/animal_repository.dart`
- Modify: `lib/core/database/drift_animal_repository.dart`
- Modify: `test/fakes/fake_animal_repository.dart`
- Create: `lib/features/animal/widgets/confirm_sighting_sheet.dart`
- Modify: `lib/features/animal/animal_card_screen.dart`
- Create: `test/confirm_sighting_test.dart`

**Interfaces:**
- Produces: `AnimalRepository.confirmSighting(Sighting)`.
- Consumes: `animalProfileProvider`, `locationServiceProvider`, `authRepositoryProvider`, `approximate()`.

**No photograph is required** (§17 says a sighting *can* include one). **An observation is required** — §32's aggregate community health data is the point, and this card's own bars are what it feeds.

- [ ] **Step 1: Write the failing tests**

Create `test/confirm_sighting_test.dart`:

```dart
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/features/animal/animal_card_screen.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/models/spotly_user.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_location_service.dart';

/// The real constructors, read from `test/fakes/`:
/// `FakeAuthRepository({SpotlyUser? initialUser, ...})` and
/// `FakeLocationService({required bool granted, GeoPoint? position})`.
Widget _app(AppDatabase db) => ProviderScope(
  overrides: [
    animalRepositoryProvider.overrideWithValue(DriftAnimalRepository(db)),
    authRepositoryProvider.overrideWithValue(
      FakeAuthRepository(
        initialUser: SpotlyUser(
          id: 'u1',
          displayName: 'Krishna',
          createdAt: DateTime(2026, 8, 1),
        ),
      ),
    ),
    locationServiceProvider.overrideWithValue(
      FakeLocationService(
        granted: true,
        position: const GeoPoint(lat: 12.97, lng: 77.59),
      ),
    ),
  ],
  child: const MaterialApp(home: AnimalCardScreen(animalId: 'a1')),
);

/// A seeded in-memory database, closed when the test ends.
Future<AppDatabase> _db(WidgetTester tester) async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  addTearDown(db.close);
  return db;
}

void main() {
  test('a confirmation lands in the journey and moves the counts', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    final repo = DriftAnimalRepository(db);

    final before = await repo.profile('a1');
    await repo.confirmSighting(
      Sighting(
        id: 'sig-test-1',
        animalId: 'a1',
        userId: 'u1',
        photoPath: null,
        location: const GeoPoint(lat: 12.97, lng: 77.59),
        health: HealthObservation.injured,
        note: null,
        observedAt: DateTime(2026, 9, 5),
      ),
    );
    final after = await repo.profile('a1');

    expect(after!.sightingCount, before!.sightingCount + 1);
    expect(
      after.observations[HealthObservation.injured],
      before.observations[HealthObservation.injured]! + 1,
    );
    expect(after.journey.last.sighting.id, 'sig-test-1');

    await db.close();
  });

  test('confirming updates the animal last-seen date', () async {
    // Otherwise the map's "last seen" and the card's journey disagree, which
    // is the same class of bug as the sightings count.
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    final repo = DriftAnimalRepository(db);

    final at = DateTime(2026, 9, 5);
    await repo.confirmSighting(
      Sighting(
        id: 'sig-test-2',
        animalId: 'a1',
        userId: 'u1',
        photoPath: null,
        location: const GeoPoint(lat: 12.97, lng: 77.59),
        health: HealthObservation.healthy,
        note: null,
        observedAt: at,
      ),
    );

    expect((await repo.byId('a1'))!.lastSeenAt, at);
    await db.close();
  });

  testWidgets('the card offers to confirm, and asks before writing', (
    tester,
  ) async {
    final db = await _db(tester);
    await tester.pumpWidget(_app(db));
    await tester.pumpAndSettle();

    final repo = DriftAnimalRepository(db);
    final before = (await repo.profile('a1'))!.journey.length;

    await tester.tap(find.textContaining('I found'));
    await tester.pumpAndSettle();

    // The sheet asks first. Nothing is written yet.
    expect(find.textContaining('Is this'), findsOneWidget);
    expect((await repo.profile('a1'))!.journey.length, before);
  });

  testWidgets('an observation is required before confirming', (tester) async {
    final db = await _db(tester);
    await tester.pumpWidget(_app(db));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('I found'));
    await tester.pumpAndSettle();

    // Yes, but no observation picked: the confirm button stays disabled.
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Confirm sighting'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('confirming updates the card without a restart', (tester) async {
    final db = await _db(tester);
    await tester.pumpWidget(_app(db));
    await tester.pumpAndSettle();

    final repo = DriftAnimalRepository(db);
    final before = (await repo.profile('a1'))!.journey.length;

    await tester.tap(find.textContaining('I found'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();

    // Scoped to the chip: the journey behind the sheet renders the same
    // label under every seeded sighting, so a bare find.text is ambiguous.
    await tester.tap(
      find.widgetWithText(ChoiceChip, HealthObservation.healthy.label),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm sighting'));
    await tester.pumpAndSettle();

    expect((await repo.profile('a1'))!.journey.length, before + 1);
    // Definition of done item 8: the card itself, not just the database.
    expect(find.text('${before + 1}'), findsWidgets);
  });
}
```

Two things this test suite depends on, both read from the source rather than assumed:

- `FakeAuthRepository({SpotlyUser? initialUser, AuthResult? signInResult})` — there is no `signedIn` flag; a user is present or it is not.
- `FakeLocationService({required bool granted, GeoPoint? position})` — `granted: false` returns null from `current()`, which is the "no fix" case, not an error.

`_db` is seeded, so `a1` exists with Task 2's backfilled journey. That is deliberate: it exercises confirmation against an animal that already has a history.

- [ ] **Step 2: Run them to verify they fail**

Run: `flutter test test/confirm_sighting_test.dart`
Expected: FAIL — `confirmSighting` is not defined.

- [ ] **Step 3: The repository method**

In `lib/shared/repositories/animal_repository.dart`:

```dart
  /// Records that someone found an animal that already exists.
  ///
  /// Separate from [publish] because there is no animal to insert — and
  /// because the two carry different risks: publish creates, this appends.
  Future<void> confirmSighting(Sighting sighting);
```

In `lib/core/database/drift_animal_repository.dart`:

```dart
  @override
  Future<void> confirmSighting(Sighting sighting) async {
    await _db.transaction(() async {
      await _db
          .into(_db.sightings)
          .insert(
            SightingsCompanion.insert(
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
            ),
          );

      // `lastSeenAt` is the map's own copy of the same fact the journey
      // holds. Leaving it stale would recreate, in a second column, exactly
      // the inconsistency this phase exists to remove.
      await (_db.update(_db.animals)
            ..where((a) => a.id.equals(sighting.animalId)))
          .write(AnimalsCompanion(lastSeenAt: Value(sighting.observedAt)));
    });
  }
```

Match the real `SightingsCompanion.insert` field names — read `publish()` directly above and copy its shape rather than trusting this listing.

- [ ] **Step 4: Extend the fakes**

```dart
  // FakeAnimalRepository
  final confirmed = <Sighting>[];

  @override
  Future<void> confirmSighting(Sighting sighting) async =>
      confirmed.add(sighting);
```

```dart
  // ThrowingAnimalRepository
  @override
  Future<void> confirmSighting(Sighting sighting) async =>
      throw Exception('no database');
```

- [ ] **Step 5: The confirmation sheet**

Create `lib/features/animal/widgets/confirm_sighting_sheet.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/health_observation.dart';
import '../../../shared/models/sighting.dart';
import '../../../shared/utils/approximate_location.dart';
import '../../auth/auth_providers.dart';
import '../../explore/explore_providers.dart';
import '../animal_providers.dart';

/// §13's confirmation: "I found this animal" → "Is this Bruno?".
///
/// Two steps rather than one button, because a misidentification writes a
/// sighting against the wrong animal and nothing later catches it. "No" is a
/// real answer, and it leads to capture.
Future<void> showConfirmSightingSheet(
  BuildContext context,
  String animalId,
  String animalName,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => Padding(
      padding: MediaQuery.of(_).viewInsets,
      child: ConfirmSightingSheet(animalId: animalId, animalName: animalName),
    ),
  );
}

class ConfirmSightingSheet extends ConsumerStatefulWidget {
  final String animalId;
  final String animalName;

  const ConfirmSightingSheet({
    super.key,
    required this.animalId,
    required this.animalName,
  });

  @override
  ConsumerState<ConfirmSightingSheet> createState() =>
      _ConfirmSightingSheetState();
}

class _ConfirmSightingSheetState extends ConsumerState<ConfirmSightingSheet> {
  bool _identified = false;
  HealthObservation? _health;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    // Guarded rather than merely disabled: on a slow device both taps land
    // before the first rebuild, and would write the sighting twice. The same
    // trap Phase 3's publish hit.
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final user = ref.read(authRepositoryProvider).currentUser;
      if (user == null) throw StateError('not signed in');

      final now = DateTime.now();
      final exact =
          await ref.read(locationServiceProvider).current() ?? defaultCentre;

      await ref
          .read(animalRepositoryProvider)
          .confirmSighting(
            Sighting(
              id: 'sig-${now.microsecondsSinceEpoch}',
              animalId: widget.animalId,
              userId: user.id,
              photoPath: null,
              // Fuzzed with the animal's own id, exactly as capture does, so
              // a confirmation cannot reveal a location the discovery hid.
              location: approximate(exact, widget.animalId),
              health: _health!,
              note: null,
              observedAt: now,
            ),
          );

      // What makes the card update without a restart. The map reads
      // lastSeenAt and the derived count, so it needs invalidating too.
      ref.invalidate(animalProfileProvider(widget.animalId));
      ref.invalidate(nearbyAnimalsProvider);

      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not save that sighting. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _identified
                ? 'How does ${widget.animalName} look?'
                : 'Is this ${widget.animalName}?',
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          if (!_identified) ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      // A different animal is a new discovery, not a
                      // correction to this one.
                      Navigator.of(context).pop();
                      GoRouter.of(context).push('/capture');
                    },
                    child: const Text('No'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => setState(() => _identified = true),
                    child: const Text('Yes'),
                  ),
                ),
              ],
            ),
          ] else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in HealthObservation.values)
                  ChoiceChip(
                    label: Text(o.label),
                    selected: _health == o,
                    onSelected: (_) => setState(() => _health = o),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // §14, verbatim, at the point of recording — the same rule
            // Phase 3's capture screen follows.
            Text(
              HealthObservation.disclaimer,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: AppColors.ink.withValues(alpha: 0.5),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.injured)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                // Disabled until an observation is chosen: §32's aggregate
                // health data is the reason a confirmation is worth writing.
                onPressed: (_health == null || _saving) ? null : _save,
                child: _saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Confirm sighting'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
```

`AppColors.injured` is the constant Task 4 Step 3 adds; this reuses it rather than introducing a second red.

- [ ] **Step 6: The button on the card**

`_Card` is a `StatelessWidget` with no `ref`. Give it the animal's id and name and put the button at the bottom of the `ListView`:

```dart
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => showConfirmSightingSheet(
                context,
                profile.animal.id,
                profile.animal.name,
              ),
              icon: const Icon(Icons.visibility_outlined),
              label: Text('I found ${profile.animal.name}'),
            ),
          ),
        ),
```

The sheet is a `ConsumerStatefulWidget`, so it reads providers itself — `_Card` needs no `ref` and stays stateless.

- [ ] **Step 7: Run everything**

Run: `flutter test`
Expected: green.

- [ ] **Step 8: Mutation-check the required observation**

Prove the disabled-button test would notice if the requirement were dropped.

Temporarily change `onPressed:` to `_saving ? null : _save`.

Run: `flutter test test/confirm_sighting_test.dart`
Expected: **FAIL** on "an observation is required before confirming".

Restore and confirm green.

- [ ] **Step 9: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(animal): I Found This — confirm a sighting from the card"
```

---

### Task 6: Device verification

**Files:** none — this task changes no code unless it finds something.

Widget tests prove the tree. They do not prove the shimmer stays cool, that the seeded journeys look like histories rather than noise, or that a confirmation survives a restart. Phase 3's ANR and Phase 2's poisoned tile cache were both invisible to `flutter test`.

- [ ] **Step 1: Build and install**

```bash
flutter build apk --debug --dart-define-from-file=env.json
```

Then install to the running emulator or device. Wipe app data first (`adb shell pm clear tech.spotly.spotly`) so the seed runs fresh with the backfill — **the animal guard means an existing install will never write the new sightings.** This is the single most likely reason for "the timeline is still empty".

- [ ] **Step 2: Verify the card**

Sign in, open Explore, tap a marker, tap **View profile**. Check:

- name, species, and a tier badge
- sightings · discoverers · first spotted, all non-zero
- characteristics as bullets on seeded animals
- observation bars totalling the sightings count
- a journey of several entries, oldest first, with names

- [ ] **Step 3: Prove the count matches the journey**

Definition of done item 9, checked against the real database rather than the UI:

```bash
adb exec-out run-as tech.spotly.spotly sqlite3 databases/spotly.sqlite \
  "select a.id, count(s.id) from animals a left join sightings s on s.animal_id = a.id group by a.id having count(s.id) = 0;"
```

Expected: **no rows.** Any animal listed has a journey the card cannot show.

Confirm the table and column names against `app_database.dart` before running this — Drift's generated names may be `animal_id` or `animalId` depending on the schema.

- [ ] **Step 4: Prove the seed marking**

```bash
adb exec-out run-as tech.spotly.spotly sqlite3 databases/spotly.sqlite \
  "select count(*) from sightings where id not like 'seed-%' and id not like 'sig-%';"
```

Expected: `0`. Every row is either seeded or user-written, and Phase 8 can tell them apart.

- [ ] **Step 5: The rarity treatments**

Open a common animal and a legendary one. The difference should be obvious without reading the badge. If it is not, the escalation is not doing its job — say so rather than declaring it done.

- [ ] **Step 6: The shimmer's cost**

Leave a legendary card open for two minutes.

```bash
adb shell dumpsys cpuinfo | head -20
```

Compare against the same reading on a common animal's card. Watch `adb logcat -s Choreographer` for skipped-frame warnings.

`dumpsys gfxinfo` cannot measure Impeller, which is why frames are judged by the absence of Choreographer warnings rather than a number — the same limitation recorded in Phase 3.

If the shimmer costs real CPU, the honest fix is to slow it or run it only while the card is the top route. Do not quietly delete it.

- [ ] **Step 7: Confirm a sighting end to end**

Tap **I found …** → **Yes** → pick an observation → **Confirm sighting**.

- the journey gains an entry **without a restart**
- the sightings count goes up by one
- the observation bar for the chosen state moves

Then kill and reopen the app, and check the entry is still there. In-memory state that looks right and was never written is a failure mode widget tests cannot see.

- [ ] **Step 8: "No" leads to capture**

Tap **I found …** → **No**. It should land on the capture camera, not a dead end.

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

All three clean.

- [ ] **Step 10: Record what was found**

Append a verification section to the spec at
`docs/superpowers/specs/2026-09-05-spotly-phase4-animal-profiles-design.md`: what was checked, the two SQL results, the CPU comparison, and anything left unproven.

Phase 3's record of *"compression not proven against a real 12MP photo"* is worth more than a claim that everything passed. Write the gaps down.

```bash
git add -A
git commit -m "docs(animal): Phase 4 device verification record"
```

---

## Verification checklist

Every item in the spec's definition of done, and where it is proved:

| # | Done when | Proved by |
|---|---|---|
| 1 | Marker → sheet → View profile opens the card | Task 3 Step 7 · Task 6 Step 2 |
| 2 | Rarity treatment escalates by tier | Task 3 test · Task 6 Step 5 |
| 3 | Stats: sightings · discoverers · first spotted | Task 1 tests · Task 3 test |
| 4 | Characteristics as bullets | Task 1 test · Task 3 test |
| 5 | A count per §14 state | Task 1 test · Task 4 test |
| 6 | Journey oldest → newest with names | Task 1 test · Task 4 test + mutation |
| 7 | Yes writes a sighting; No goes to capture | Task 5 tests · Task 6 Steps 7–8 |
| 8 | Counts update without a restart | Task 5 test · Task 6 Step 7 |
| 9 | **No count disagrees with its journey** | Task 1 Step 1 test · Task 6 Step 3 |
| 10 | **Seeded rows marked for Phase 8** | Task 2 test + mutation · Task 6 Step 4 |
| 11 | No `lib/features/` file imports Drift | `test/architecture_test.dart` |
| 12 | analyze clean · tests green · APK builds | Task 6 Step 9 |

Items 9 and 10 are the two that matter. Both are checked twice — once in a test, once against the device's own database — because the bug this phase exists to fix was a stored number that every test believed.
