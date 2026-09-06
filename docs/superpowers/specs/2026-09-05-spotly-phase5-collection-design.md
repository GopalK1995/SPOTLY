# Spotly — Phase 5: Collection — Design

**Date:** 2026-09-05
**Status:** Approved (Sections 1–3)
**Source of truth:** `Spotly_Complete_PRD.docx` — this refines it, never contradicts it.
**Builds on:** Phase 0 (foundation), 1 (auth), 2 (tiles), 3 (capture), 4 (animal cards)
**Scope:** PRD Phase 5 — personal discoveries, species groups, statistics, badges.

---

## 0. What the device said before anything was designed

```
animals created_by <your account>   30
species categories in use           Mammal 14 · Bird 11 · Reptile 2 · Other 2 · Insect 1
sightings you confirmed              2
badges 0   user_badges 0   friends 0
```

Three findings, each of which changed the design:

**You already "discovered" all 30 animals.** Phase 1's handover hands every seeded animal to
the first person who signs in. Untouched, the Collection would open at 30 of 30 and unlock
*Collector — 25 discoveries* before you had done anything. This is the same class of
dishonesty Phase 4 spent six tasks removing from the sightings count.

**The PRD's grouping does not match the data.** §18 asks for Dogs / Cats / Birds / Other. The
seed stores taxonomic classes, so a street dog, a cow and a langur share one shelf.

**`badges` and `user_badges` have existed since Phase 0 and have never held a row.**

---

## 1. Decisions taken during brainstorming

| Question | Decision | Why |
|---|---|---|
| What counts as *your* discovery | **Only what you captured yourself** | A collection that celebrates 30 animals you did not find is the Phase 4 bug wearing a different hat |
| How animals are grouped | **A `group` field on species data** | §19 already establishes that rarity is configured from data, not hard-coded; grouping earns the same treatment |
| What "area" means | **Real place names, resolved once at capture** | Chosen over a coordinate grid: "Basavanagudi" is worth reading, "cell 12,77" is not |
| How a badge is stored | **State derived, only the unlock date written** | A stored boolean about a derivable fact is exactly what drifted in Phase 4 |
| Badges not yet reachable | **All seven shown, locked ones greyed with progress** | Honest about what is reachable, and Phase 6 lights them up with no screen change |

---

## 2. The collection starts empty, and that is the point

Phase 1's `FirstSignInHandover` exists **specifically** so that "animals I discovered" is not
empty — that is its documented justification, written before this screen existed. Section 1
retires that reasoning.

Seeded animals now belong to the invented discoverers from Phase 4's backfill. The handover
shrinks to what its name actually says: create the local user row on first sign-in.

Three consequences, all deliberate:

- **The Discoveries tab opens empty** for a new user, with an empty state that points at the
  camera. This is correct: you have not discovered anything yet.
- **The animal card's "first discovered by" starts naming Arun, Priya, Rahul or Meera**
  instead of you — which matches the PRD's own example, *"First discovered by: Krishna"*, a
  person who is not the reader.
- **Phase 1's five handover tests get reworked**, including the mutation-checked idempotency
  case. That case protects `createdAt` on a repeat sign-in and stays; the two that assert
  animals are reassigned invert. Phase 4 added a sixth asserting sightings are reassigned,
  which inverts too, and `seed_backfill_test.dart`'s "once signed in" case expects the
  discovery to name the signed-in user — after this it names a seed discoverer.

`createdBy` is read in exactly three places — the handover, the seed, and
`publish()` — so the blast radius of this change is small. Checked, not assumed.

The placeholder owner `'u1'` disappears entirely. The seed assigns each animal and its
discovery sighting to a seed user directly, so nothing in the database ever points at an id
with no row behind it.

### The honest cost

Anyone who has already installed the app has 30 animals attributed to them. There is no
migration for that and none is written: the app is pre-release, the fix is `pm clear`, and
inventing a heuristic to un-attribute animals would be more dangerous than the problem.

---

## 3. Shelves, and the first migration

### Grouping

`species_table` gains a shelf column: `Dog`, `Cat`, `Bird`, `Insect`, `Other`. Distinct from
`category`, which stays as the taxonomic class — they answer different questions, and
collapsing them would lose the biology to satisfy a layout.

**Named `groupName`, not `group`.** `GROUP` is an SQL keyword, and a Drift column called
`group` generates DDL and queries that depend on the engine quoting it correctly. Found in
spec self-review by reading `app_database.dart` rather than trusting the obvious name. The
same review turned up an `active` boolean on `species_table` that nothing currently reads —
left alone, but worth knowing about before adding a second flag beside it.

The seed already upserts species on every launch (a Phase 3 decision, so that a new species is
never unreachable for an existing install), which means the new values populate themselves.

### This is Spotly's first schema migration

`schemaVersion` has been `1` since Phase 0 and there is **no `MigrationStrategy` at all**.
Phase 4 deliberately avoided a migration — it left a dead column in place rather than force
one. Phase 5 cannot: two new columns are required by decisions already taken.

So this phase writes the migration machinery Spotly has never had:

- `schemaVersion` → 2
- `MigrationStrategy` with `onUpgrade` adding `species_table.group_name` and
  `animals.discovery_place`
- A test that opens a **version-1 database, migrates it, and reads both new columns** — not a
  test that the current schema works, which would pass without any migration at all

That last point is the one worth getting right. A migration test that starts from the current
schema tests nothing. Phase 8's offline sync will be the first thing to genuinely depend on
this working.

### Place names

`animals` gains a nullable `discovery_place`, resolved **once, at capture**, and never again.

| Where | What happens |
|---|---|
| Capture | Reverse-geocode the exact position, store the locality on the animal |
| Collection | Reads the stored string. **No network call, ever** |
| Offline capture | The place is null. The discovery still saves |

Geocoding must never block or fail a capture. It is decoration on a discovery, not part of it —
a photo saved and an animal placed on the map are the capture succeeding, with or without a name
for the neighbourhood.

`geocoding 5.0.0` resolves cleanly (`pub add --dry-run`, run before this was designed rather
than after — the Protomaps lesson from Phase 2). It calls the **platform's own** geocoder,
Android `Geocoder` and iOS `CLGeocoder`, so there is no API key and no third-party service of
our choosing. Android's does require connectivity, which is why the null path is a first-class
case and not an error.

Seeded animals carry hard-coded place names, since their coordinates are fixed and inventing a
geocoder call for demo data would be absurd.

**Privacy:** the place stored is a locality — "Basavanagudi" — resolved from the *approximate*
position, never the exact one. §22 forbids exposing residential addresses, and a neighbourhood
name derived from an already-fuzzed point cannot.

---

## 4. What the Collection screen is

§18: *"The collection should feel like a modern field guide, not a spreadsheet."*

```
╭─────────────────────────────╮
│  YOUR FIELD GUIDE           │
│                             │
│    7        4       3       │  discovered · species · areas
│                             │
├─────────────────────────────┤
│  ▸ Dogs                 3   │
│    [card] [card] [card]     │  the Phase 4 cards, small
│  ▸ Birds                2   │
│    [card] [card]            │
│  ▸ Other                2   │
├─────────────────────────────┤
│  BADGES                     │
│  ★ First Spot   ★ Rare Find │
│  ○ Collector        7/25    │
│  ○ Explorer          3/5    │
│  ○ Friend Finder  soon      │
╰─────────────────────────────╯
```

Grouped shelves of cards, not a flat grid. Tapping a card opens **the same
`/animal/:id` route Phase 4 built** — which is why that was made a standalone route rather
than a taller bottom sheet. Phase 5 gets the card for free.

### Statistics

| Stat | Source |
|---|---|
| Animals discovered | `count(animals where createdBy = me)` |
| Species collected | `count(distinct speciesId)` — with the total, e.g. "4 of 17" |
| Areas explored | `count(distinct discoveryPlace)`, nulls excluded |
| Rarity spread | grouped by tier, so a Rare Find reads as an achievement |

All derived. Nothing about the collection is stored twice.

### Empty state

A new user sees the field guide's cover, not an error: the three stats at zero, and one line
pointing at the camera. §18's "collection progress" is meaningful precisely because it starts at
zero.

---

## 5. Badges

Seven, from §20, all shown. Locked ones greyed with their progress.

| Badge | Criterion | Reachable in Phase 5 |
|---|---|---|
| First Spot | 1 discovery | ✅ |
| Collector | 25 discoveries | ✅ |
| Bird Watcher | 10 birds | ✅ (uses the new `groupName`) |
| Rare Find | a rare species discovered | ✅ |
| Explorer | 5 distinct areas | ✅ (needs §3's place names) |
| Community Helper | 25 sightings confirmed | ✅ mechanically, slow in practice |
| Friend Finder | 10 friend discoveries confirmed | ❌ — friends are Phase 6 |

*Friend Finder* renders locked with "coming with Friends" rather than a progress bar, because a
bar stuck at 0/10 with no way to move it reads as broken.

### Derived state, stored date

Whether a badge is earned is **recomputed from your data every time**. It cannot drift, and
changing a criterion later cannot leave stale rows disagreeing with reality.

The only thing written is **when it first unlocked**, into `user_badges.earnedAt`. That is a
fact about a moment, not a duplicate of a countable thing — safe to store because nothing can
recompute it later.

```
earned  = criteria(myData)        recomputed, always true to the data
earnedAt = first time earned was true, written once, never revised
```

If the row is missing, the badge still shows as earned — the date is a nicety, not the source of
truth. That asymmetry is the whole design: a lost row costs a date, never a badge.

`badges` is seeded with the seven definitions, so §20's names, descriptions and icons live in
data like everything else.

### Not in this phase

Confetti and haptics on unlock. Phase 0 specified them and Phase 9 is Polish; a badge that
appears quietly is still earned. Notifications on unlock are Phase 7 — the stored `earnedAt` is
what will make that possible.

---

## 6. Scope

### Files

| Path | |
|---|---|
| `lib/core/database/app_database.dart` | *modify* — schemaVersion 2, MigrationStrategy, two columns |
| `lib/core/database/seed_data.dart` | *modify* — species groups, seed owners, places, badge definitions |
| `lib/core/auth/first_signin_handover.dart` | *modify* — stops claiming animals and sightings |
| `lib/shared/models/species.dart` | *modify* — `groupName` |
| `lib/shared/models/badge.dart` | *create* |
| `lib/shared/models/collection_summary.dart` | *create* — the aggregate, as Phase 4 did for the card |
| `lib/shared/repositories/collection_repository.dart` | *create* |
| `lib/shared/repositories/place_name_service.dart` | *create* — interface only |
| `lib/core/location/platform_place_name_service.dart` | *create* — the geocoding call |
| `lib/core/database/drift_collection_repository.dart` | *create* |
| `lib/features/discoveries/discoveries_screen.dart` | *modify* — replaces the placeholder |
| `lib/features/discoveries/collection_providers.dart` | *create* |
| `lib/features/discoveries/widgets/collection_stats.dart` | *create* |
| `lib/features/discoveries/widgets/species_shelf.dart` | *create* |
| `lib/features/discoveries/widgets/badge_wall.dart` | *create* |
| `lib/features/capture/screens/capture_confirm_screen.dart` | *modify* — resolve the place |

**One new dependency:** `geocoding 5.0.0`, verified resolvable before this was written.

### Tasks — six

1. The migration: schemaVersion 2, both columns, and a real version-1 upgrade test
2. Seed groups, seed owners, places and badge definitions; shrink the handover
3. `CollectionSummary` + repository + derived statistics
4. The Collection screen: stats, shelves, empty state
5. Badges: derived state, stored unlock date, the badge wall
6. Device verification

### Definition of done

1. A new user's Collection is **empty**, with a state that points at the camera
2. Capturing an animal adds it to the right shelf
3. Shelves group by the new species `groupName`, not the taxonomic class
4. Stats show discovered · species collected · areas explored, all derived
5. A discovery made online carries a real place name; one made offline saves anyway
6. Tapping a collection card opens the Phase 4 animal card
7. All seven badges render; earned ones show a date, locked ones show progress
8. **A version-1 database upgrades to version 2 and both new columns are readable**
9. **No badge state is stored — only its unlock date**
10. Seeded animals belong to seeded discoverers; nothing points at an id with no row
11. No file under `lib/features/` imports Drift or geocoding
12. `flutter analyze` clean · tests green · APK builds

Items 8 and 10 are the ones that matter. 8 is the machinery every later phase depends on; 10 is
the honesty this phase exists for.

### Not in this phase

Friends and friend badges (Phase 6) · share cards (Phase 6) · notifications on unlock (Phase 7)
· confetti and haptics (Phase 9) · editing or removing a discovery.

---

## 7. Risks

| Risk | Assessment |
|---|---|
| **The first migration** | Nothing has ever exercised Drift's migration path here. The test must start from a real version-1 database, or it proves nothing — a test built on the current schema passes with no migration written at all |
| **Rewriting Phase 1's handover** | Five tests cover it, one mutation-checked. Two invert, the idempotency guard stays. Extending it in Phase 4 left them green; inverting them is a larger change and needs the same care |
| **Geocoding is a network call in disguise** | Android's `Geocoder` needs connectivity despite being a platform API. The null path is the common case in the field, not the exception. Never blocks a capture |
| **Existing installs keep their 30 attributed animals** | Accepted and written down. Pre-release, and `pm clear` is the fix |
| **An empty first screen reads as broken** | The empty state carries the whole burden of explaining that this is correct. Worth more design attention than the populated one |

---

## 8. Process record

The three brainstorming sections were presented and approved individually. The device was
queried before designing — the same move that made Phases 3 and 4 correct, and it produced all
three findings in §0.

The user chose real place names over a coordinate grid, having been told it needed a dependency
and would not work offline. `flutter pub add --dry-run geocoding` was run **before** writing
this, rather than designing around a package and discovering later that it does not resolve —
the mistake made twice with Protomaps in Phase 2.

---

## 9. Device verification record

**2026-09-06 · emulator-5554 · Android 16 (API 36) · debug APK**

### The upgrade path, on a real version-1 database

Deliberately installed **over** the existing install rather than wiping first: the
emulator held a genuine version-1 database with 30 rows, which is the only way to prove
the migration on real data.

| Check | Result |
|---|---|
| **DoD 8** — `PRAGMA user_version` after upgrade | **2** ✅ |
| `group_name` and `discovery_place` present | both ✅ |
| Shelves filled by the launch upsert | Bird 5 · Cat 1 · Dog 1 · Insect 1 · Other 9 |
| Badge definitions reached an existing install | 7 ✅ |
| **DoD 7** — badge wall | 5 earned with dates, Explorer `0/5` with a bar, Friend Finder "Coming with Friends" and no bar |

Two design decisions were proved necessary rather than merely reasoned about: writing
`groupName` on the **update** path of the species upsert, and seeding the badge
definitions **outside** the animal guard. Either one placed differently and this existing
install would have migrated to a version-2 schema it never populated.

### A false alarm worth recording

The first reading after upgrade said `user_version = 1` and reported neither column. The
migration had in fact run — the values were sitting in the write-ahead log, and
`adb ... run-as sqlite3` opens its **own** connection to the main database file.

**Force-stop the app before reading its database with a separate sqlite3 connection**, or
a working migration reads as a broken one. Ten minutes were spent chasing a bug that did
not exist, which is cheap only because the habit is now written down.

### The fresh path

`pm clear`, relaunch, read before signing in:

| Check | Result |
|---|---|
| `user_version` on a brand-new database | **2** — `onCreate` is not skipped by the presence of `onUpgrade` |
| **DoD 10** — seeded animal owners | `seed-u-arun 8 · priya 8 · meera 7 · rahul 7` ✅ |
| Animals with an owner that has no user row | **none** ✅ |
| Sightings with an observer that has no user row | **none** ✅ |
| Places seeded | six localities, five animals each — the Explorer threshold is reachable |
| **DoD 9** — `user_badges` columns | `id, user_id, badge_id, earned_at`. No earned flag ✅ |

### The documented cost, observed

The upgraded install kept its 30 claimed animals and shows "30 Discovered · 14 of 17
Species · **0 Areas**" — the animals predate place names, and the animal seed is guarded
so they never received any. This is the state §2's "honest cost" predicted for an existing
tester. A fresh install does not have it.

### The UI, verified on device

Signed in on the fresh install, then driven through the whole flow.

| Check | Result |
|---|---|
| **DoD 10 after sign-in** | `animals where created_by not like 'seed-%'` → **0**. The handover claimed nothing ✅ |
| **DoD 1** — the empty field guide | "0 Discovered · 0 of 17 Species · 0 Areas" above "Spot your first animal to start your field guide." Reads as an invitation, not an error ✅ |
| **DoD 2** — capture lands on the right shelf | Street Dog "Shadow" → **Dog** shelf, real photo ✅ |
| **DoD 5** online | `discovery_place = Bengaluru`, published in **6.6s** ✅ |
| **DoD 5** offline | Aeroplane mode: `discovery_place = <null>` and **the discovery saved anyway**, in 10.2s ✅ |
| **DoD 6** — card tap-through | Opens the Phase 4 animal card unchanged ✅ |
| Stats after two captures | "2 Discovered · 2 of 17 · **1 Areas**" — the offline capture counts as a discovery but not as an area ✅ |
| Shelf order | Dog then Bird, the fixed order rather than insertion order ✅ |

That "1 Areas" against two discoveries is the null-place rule from Task 3, holding on
hardware rather than only in a unit test.

### Two things worth knowing

**The place resolved to the city, not a neighbourhood.** The emulator's synthetic location
has no `subLocality`, so `PlatformPlaceNameService` fell through to `locality` and returned
"Bengaluru". That is the designed fallback chain working, not a defect — but it means the
neighbourhood-level naming the spec describes is still unproven, and will only show on a
real device in a real city.

**The offline capture took 10.2 seconds.** Bounded and successful, but slower than the
online one: the geocoder spends its full five-second timeout before giving up. Phase 4's
record already flagged that capture's *location* call is unbounded, unlike the confirm
sheet's; this adds a second bounded-but-slow call in front of it. Worth revisiting if
capture ever feels sluggish in the field — recorded rather than fixed, because it is
Phase 3 code and outside this phase's scope.

### Full check

`flutter analyze` clean · **183 tests pass** · APK builds.

Every definition-of-done item is verified, ten of them on a device.
