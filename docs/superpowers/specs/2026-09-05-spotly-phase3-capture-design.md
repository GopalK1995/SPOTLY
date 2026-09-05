# Spotly — Phase 3: Capture — Design

**Date:** 2026-09-05
**Status:** Approved (Sections 1–3)
**Source of truth:** `Spotly_Complete_PRD.docx` — this refines it, never contradicts it.
**Builds on:** Phase 0 (foundation + map), Phase 1 (auth), Phase 2 (map tiles)
**Scope:** PRD Phase 3 — camera, photo compression, species, name, characteristics, observation,
approximate location, publish.

---

## 1. Decisions taken during brainstorming

| Question | Decision | Why |
|---|---|---|
| Where does a capture go? | **Local only** — Drift + device file | The PRD's roadmap puts sync at Phase 8, and Phase 1 deferred it for the same reason. Capture works with no signal and costs nothing to store |
| How is the photo taken? | **In-app preview** (`camera`) | The continuous, game-like feel the Phase 0 brief asks for. Costs camera lifecycle handling and awkward emulator verification |
| What does the user pick from? | **Specific species, extending the seeded list** | Rarity is the game mechanic and it lives on species. "Bird" has no meaningful tier, so the PRD's nine broad categories would kill rarity for every capture after Phase 0 |

### Dependencies verified before designing

Phase 2's rule — *treat any new plugin as guilty until `pub add --dry-run` proves otherwise* —
applied first this time. All three resolve cleanly against the current lockfile:

```
camera 0.12.1                  (pulls camera_android_camerax — PRD §26 asks for CameraX)
image_picker                   (resolves; not used, see above)
flutter_image_compress 2.5.1
```

No conflicts, unlike the `flutter_map` ecosystem.

### Deviation from PRD §11 — the species list

PRD §11 lists nine categories: Dog, Cat, Bird, Cow, Goat, Horse, Monkey, Butterfly, Other. Phase 0
seeded eight specific species with rarity tiers: Street Dog, House Cat, House Crow, Rock Pigeon,
Palm Squirrel, Garden Lizard, Kingfisher, Slender Loris.

Using the categories would mean every captured "Bird" has the same rarity, so the tier system —
PRD §19, and the thing that makes a discovery feel like one — would apply only to the 30 seeded
animals and die from Phase 3 onward.

The list is therefore **specific species, extended from the seeded set**, which honours §11's
binding requirement: *"The list must be data-driven so additional species can be added later
without a client update."* The list lives in the `species` table, not in code. `Other` is retained
as an entry so nothing is unloggable.

---

## 2. Architecture

### The camera boundary

`lib/features/capture/` must never import `package:camera`. The guard enforces it; Task 1 adds the
ban.

```
lib/core/camera/spotly_camera_view.dart   ← the only file importing package:camera
    takes  onCaptured: (String path) {}

lib/features/capture/…                    ← passes a callback, never names the vendor
```

The same shape as `SpotlyMapView`'s `markerBuilder`. A camera preview is a *widget*, not data, so
the boundary is a presentational widget with a callback rather than a plain data interface.

### Photos: one field, two kinds of path — a bug found while designing

`AnimalMarker` and `AnimalDetailSheet` both call `Image.asset(animal.photoUrl)`. Seeded animals
carry asset paths (`assets/mock/dog.jpg`); a captured photo is a **file path on disk**, which
`Image.asset` cannot load.

Left alone, every captured animal would silently fall back to the grey paw glyph — and the
`errorBuilder` added in Phase 0 would hide the failure rather than surface it.

One shared widget resolves both:

```dart
// lib/shared/widgets/animal_photo.dart
//   starts with 'assets/'  -> Image.asset   (seeded)
//   otherwise              -> Image.file    (captured)
```

Both call sites switch to it.

### One capture writes two rows

| Table | Contents |
|---|---|
| `animals` | the animal — name, species, photo, approximate location, createdBy |
| `sightings` | the discoverer's own first sighting — photo, location, time, observer, health observation |

The PRD's model builds an animal's profile *from* its sightings (§12, §24). If capture writes only
the animal, Phase 4's timeline starts empty for every animal ever created, and Phase 6's "confirm a
sighting" has nothing to append to.

### Two things the self-review corrected here

**`Sighting` already exists** — `lib/shared/models/sighting.dart`, carrying `id`, `animalId`,
`userId`, `observedAt` and an optional `note`. It is *unused* and too thin: the `sightings` table
also has `photo`, `lat`, `lng` and `healthObservation`, all of which capture must write. So it is
**extended**, not created. `HealthObservation` genuinely is new.

**There is a name collision waiting.** Drift generates a row class from each table, and `Sightings`
carries no `@DataClassName` — so the generated class is called `Sighting`, exactly colliding with
the domain model above. `Animals` already dodges this with `@DataClassName('AnimalRow')`; nobody
did the same for `Sightings`.

They coexist today only because no single file imports both. `DriftAnimalRepository.publish()`
imports both by definition, so **Task 1 adds `@DataClassName('SightingRow')` to the `Sightings`
table and regenerates** — before any code depends on the current name. Phase 0 hit this exact
collision with `Animal` and Phase 1 pre-empted it by naming `SpotlyUser`; this is the third time,
so it is worth stating as a rule: *every Drift table whose row shares a name with a domain model
needs an explicit `@DataClassName`.*

### Approximate location is a privacy requirement

PRD §25: *"Public location is approximate."* §13 repeats it for animal profiles.

The stored coordinate is fuzzed at creation — roughly a 150 m offset, derived deterministically
from the animal id so the pin does not wobble between reads.

**The exact position is never stored.** An approximation you can reverse is not one, and keeping
the true coordinate "just in case" is how location data leaks.

The fuzzing lives in `lib/shared/utils/approximate_location.dart` as pure functions — no plugins,
no I/O — so it is exhaustively testable, which for a privacy control matters more than convenience.

### Observations, verbatim from §14

Four states: 🟢 Looks healthy · 🟡 Looks weak / needs attention · 🔴 Visible injury · ⚪ Not sure.

Optional tags: limping, very thin, skin issue, wound, unable to walk, other.

Mandatory disclaimer, exact wording: *"Spotly observations are community observations and are not
medical diagnoses."*

That disclaimer exists for an ethical reason (§14, §31), so it gets a test asserting it is on
screen — not merely a line of markup that a later refactor can quietly drop.

---

## 3. The flow

### Ten PRD steps, three screens

§11 lists ten steps. Ten screens is punishing for something done one-handed in the street.

| Screen | PRD steps |
|---|---|
| **1. Camera** | Open camera · Capture · Retake or confirm |
| **2. Details** | Select species · Name · Characteristics · Observation |
| **3. Confirm & publish** | Confirm approximate location · Publish |

Screen 1 is one widget with two states: viewfinder, then the frozen shot with **Retake** / **Use
this photo**. Screen 2 is a single scrolling form rather than a wizard, so the whole ask is visible
before answering begins.

### Where "+ Spot" lives

On **Explore**, as a floating button — where you already are when something walks past. Bottom
right becomes:

```
   (⌖)   recentre   — secondary, smaller, moves up
   (＋)  Spot       — primary, larger, bottom
```

Not a fifth nav tab: capture is an action, not a place, and a five-item bar with an odd one out
reads as a mistake.

### Required and optional

| Field | | Why |
|---|---|---|
| Photo | required | A discovery *is* a photograph (§11) |
| Species | required | Drives rarity |
| Name | required | §11, and "Bruno" is the point |
| Observation | required, but ⚪ Not sure always available | A skippable health field gets skipped, and §32's aggregate data becomes meaningless |
| Characteristics | optional | §11 says "optionally" |

### Abandoning halfway

Not in the PRD, and the case that leaves rubbish behind.

- **Photo taken, then back** → confirm *"Discard this spot?"* An animal that has wandered off is not
  re-photographable.
- **Back before the shutter** → straight out. Nothing to lose.
- **Either way the temporary file is deleted.** Otherwise every abandoned capture leaks megabytes
  into app storage, invisibly and forever.

### Compression happens at capture, not at upload

§26 says compress before upload — but upload is Phase 8, and an uncompressed 12MP photo is ~4 MB.
Thirty discoveries would be ~120 MB of device storage for a feature that has not shipped yet.

So: compress on capture, store only the compressed file. About 1600 px on the long edge at 85%
quality — enough to identify an animal, roughly a tenth the size.

### The disclaimer's position

Directly beneath the observation picker on screen 2, where the claim is being made — not on screen
3 where it reads as boilerplate nobody sees.

---

## 4. Scope

### Files

| Path | Change |
|---|---|
| `lib/shared/models/sighting.dart` | *modify* — exists but lacks photo, lat/lng, health |
| `lib/shared/models/health_observation.dart` | *create* — the §14 enum |
| `lib/core/database/app_database.dart` | *modify, Task 1* — `@DataClassName('SightingRow')` + regenerate |
| `lib/shared/repositories/animal_repository.dart` | *modify* — add `publish(...)` |
| `lib/shared/widgets/animal_photo.dart` | *create* — asset vs file |
| `lib/shared/utils/approximate_location.dart` | *create* — pure fuzzing |
| `lib/core/camera/spotly_camera_view.dart` | *create* — only file importing `camera` |
| `lib/core/camera/photo_store.dart` | *create* — compress + save |
| `lib/core/database/drift_animal_repository.dart` | *modify* — implement `publish` |
| `lib/features/capture/capture_providers.dart` | *create* |
| `lib/features/capture/capture_draft.dart` | *create* — in-progress state |
| `lib/features/capture/screens/*.dart` | *create* — three screens |
| `lib/features/explore/explore_screen.dart` | *modify* — + Spot FAB, recentre moves up |
| `lib/features/explore/widgets/animal_marker.dart` | *modify* — use `AnimalPhoto` |
| `lib/features/explore/widgets/animal_detail_sheet.dart` | *modify* — use `AnimalPhoto` |
| `lib/navigation/app_router.dart` | *modify* — capture routes |
| `test/fakes/fake_animal_repository.dart` | *modify* — `publish` |
| `pubspec.yaml` | *modify* — `camera`, `flutter_image_compress` |
| `test/architecture_test.dart` | *modify, Task 1* — **add** `package:camera`, `package:flutter_image_compress` |

### Tasks — six

1. Models, the `SightingRow` rename + regenerate, `publish` on the repository, `AnimalPhoto`, guard bans
2. Approximate-location fuzzing (pure logic)
3. Camera view and photo store
4. The three screens and draft state
5. Publish wiring: router, Explore FAB, marker refresh
6. Device verification

### Definition of done

1. "+ Spot" on Explore opens the camera
2. A photo can be taken, reviewed, and retaken
3. Species, name and observation are required; characteristics optional; ⚪ Not sure always available
4. The §14 disclaimer is on screen with the observation picker
5. Publishing writes **one animal and one sighting** to Drift
6. The new animal appears on the map immediately, with the rarity ring of its species
7. **The captured photo renders on the marker and in the detail sheet** — not the paw fallback
8. The stored coordinate is fuzzed; the exact position is never persisted
9. Abandoning a capture deletes the temporary photo file
10. No file under `lib/features/` imports `package:camera` or `package:flutter_image_compress`
11. `flutter analyze` clean · all tests green · no existing guard ban removed or weakened
12. APK builds, installs, runs

Item 7 is the one that would otherwise ship broken and invisible.

### Not in this phase

Uploading photos or animals to Supabase · the offline queue · editing or deleting a discovery ·
confirming someone else's sighting (Phase 6) · animal profile screens (Phase 4) · badges (Phase 5).

---

## 5. Risks

| Risk | Assessment |
|---|---|
| **The emulator's camera is unreliable** | Its virtual camera is a synthetic scene and `package:camera` is often flaky on it. If it will not initialise, everything downstream is verified with an injected fake photo and the unproven part is stated plainly — not reported as green |
| `camera` needs a native build | Phase 0 lost time to `path_provider_android` and NDK 28. Resolution is verified, but a native build failure is possible and would surface at Task 3, not before |
| Storage growth | Compression at capture is the mitigation. Thirty captures should be ~10 MB, not ~120 MB |
| Fuzzing is a privacy control | Pure functions, exhaustively tested. A bug here leaks real locations, so it is not treated as cosmetic |
| Regenerating Drift touches a 2,000-line generated file | `@DataClassName('SightingRow')` requires `build_runner`. Done in Task 1, before anything depends on the old name, so the churn lands once and early |

---

## 6. Process record

Ran the Superpowers brainstorming skill, architectural path. Three clarifying questions asked one
at a time. Dependencies were verified with `pub add --dry-run` **before** designing around them —
the explicit lesson from Phase 2, where a chosen approach turned out to be impossible after the
decision had been made twice.

Sections 1 and 2 were presented and approved individually. Section 3 was approved before being
presented; it was then summarised in chat before this document was written, so nothing here is
unseen.
