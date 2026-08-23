# Spotly — Phase 0 + Explore Map — Design

**Date:** 2026-08-23
**Status:** Approved (Sections 1–3)
**Source of truth:** `Spotly_Complete_PRD.docx` — this document refines it, never contradicts it.
**Scope:** PRD Phase 0 (Foundation) plus the visible slice of Phase 2 (Explore map).

---

## 1. Visual design direction

**Bright, playful, game-like.** High energy, saturated, rewarding — closer to Pokémon GO and
Duolingo than to a field guide. Discovery moments should pop, bounce and celebrate.

Explicitly avoided: Material purple, default Flutter blue, muted/earthy palettes, sterile greys.

### Palette

| Role | Hex | Use |
|---|---|---|
| Primary | `#22C55E` | Buttons, active states, brand |
| Secondary | `#38BDF8` | Map accents, friends, social |
| Discovery | `#FACC15` | The "you found something" colour |
| Surface | `#FFFFFF` | Cards |
| Background | `#F0FDF4` | Soft mint — never grey |
| Ink | `#0F1E17` | Deep green-black |

Dark mode inverts to a deep charcoal-green. Non-negotiable: the app is used outdoors at dusk.

### Rarity tiers (PRD §19)

| Tier | Hex | Treatment |
|---|---|---|
| Common | `#22C55E` | Flat |
| Uncommon | `#38BDF8` | Flat |
| Rare | `#A855F7` | Subtle glow |
| Epic | `#EC4899` | Glow + sparkle |
| Legendary | `#F59E0B` | Animated shimmer |

### Typography

- Headings: **Fredoka** (fallback Baloo 2) — rounded, friendly, playful
- Body: **Nunito** — soft, warm, readable outdoors
- Numbers/stats: heavy weight, **tabular figures**, so counters don't jitter as they tick

### Map treatment

The map is the centrepiece (PRD §8) and is styled **stylised and saturated** — bright greens for
parks, clear blue water. A game map, not a navigation app.

**Markers:** circular animal photo, thick coloured ring indicating rarity tier, drop shadow,
bounce-in on appear. Clusters are bold numbered bubbles.

### Motion

Buttons squash on press and spring back · new discoveries bounce in with scale overshoot ·
counters tick rather than snap · badge unlocks get confetti · haptics on every meaningful action.

Shape language: chunky rounding (20–28px), thick soft shadows, generous padding.

---

## 2. Architecture

### Layering

```
UI (widgets)
    ↓ watches
Riverpod providers          — state, no I/O
    ↓ calls
Repository interfaces       — pure Dart, zero package imports
    ↓ implemented by
Data sources                — Drift, tiles, geolocator, Supabase (later)
```

### THE TWO RULES (binding on all contributors, human or agent)

> **1. Feature code must never import infrastructure or vendor packages.**
> Features may depend only on domain models, repository/service interfaces, and Riverpod providers.
> Infrastructure implementations may import Drift, Supabase, geolocator, flutter_map, camera
> packages. A provider is responsible for wiring an interface to its implementation.

> **2. No mocking framework is required.** Every repository interface must be testable through
> small hand-written fake implementations.

Rule 2 is the test that proves Rule 1 is real rather than decorative: if a fake is awkward to
write, the interface has leaked.

### Repository shape — local and remote are peers, not replacements

Drift is local/offline; Supabase is remote. They **coexist**. Supabase is not a drop-in
replacement for Drift, and the architecture must not assume it is.

```
                 AnimalRepository
                        │
          ┌─────────────┴─────────────┐
   LocalAnimalDataSource      RemoteAnimalDataSource
          │                            │
        Drift                       Supabase
          └─────────────┬─────────────┘
                        │
                 sync-aware repository
```

- **Phase 0:** `AnimalRepository` → Drift → seeded animals
- **Phase 1+:** `AnimalRepository` → sync-aware repository → Drift **and** Supabase

This shape is required by DoD #60 ("offline capture does not lose the discovery").

### Phase 0 abstractions

| Interface | Phase 0 implementation | Later |
|---|---|---|
| `AnimalRepository` | Drift + seeded mock data | + Supabase via sync repository |
| `TileProvider` | **Protomaps** (`.pmtiles`, regional extract) | MapTiler / self-hosted |
| `LocationService` | `geolocator`, foreground only | unchanged |
| `AuthRepository` | Fake local user | Supabase Auth (Phase 1) |

### Tile provider decision

`TileProvider` owns all provider-specific configuration. Nothing in the Explore feature knows
where tiles come from.

**Phase 0 default: Protomaps.** Rationale: PRD §25 forbids depending on unrestricted public OSM
tiles (correct — the OSMF tile usage policy prohibits app use), and every hosted free tier requires
an API key and carries a quota. Protomaps is a file we own: no account, no key, no quota, and it
works fully offline, which matches the offline-first principle. Trade-off: a regional extract
rather than global coverage, and a larger repo/asset.

**MapTiler remains a supported alternative** behind the same interface, for when global coverage
is needed. Swapping is a provider override, not a feature change.

### Package choices

| Concern | Choice | Rationale |
|---|---|---|
| Map rendering | **`flutter_map`** | Markers are real Flutter widgets. The design depends on animated, photo-based, custom-shaped markers with rarity rings and bounce — trivial as widgets, painful as native annotations. Mature clustering plugin satisfies §30. |
| State | Riverpod (code-gen) | PRD §25; compile-time safety |
| Local DB | Drift / SQLite | PRD §25 |
| Navigation | `go_router` | Declarative + deep links, needed for PRD §23 sharing |
| Location | `geolocator` | Foreground only in MVP |
| Testing | `flutter_test`, `integration_test` | PRD §25; hand-written fakes only |

### Folder structure

Exactly PRD §29 — `lib/core/{database,network,location,maps,permissions,storage,theme}`,
`lib/features/{onboarding,auth,explore,capture,animal,sightings,discoveries,friends,profile,notifications,moderation}`,
`lib/shared/{widgets,models,utils}`, `lib/navigation/`.

### Database tables

All **9** entities from PRD §24 — `users`, `animals`, `sightings`, `species`,
`animal_characteristics`, `badges`, `user_badges`, `friends`, `reports` — plus two additions the
PRD's requirements imply but its model omits, for **11 tables total**:

- **`pending_uploads`** — queue for offline captures (DoD #60)
- **`sync_state`** — last-synced timestamps, so Phase 1 sync is additive rather than a rewrite

---

## 3. Scope

### In this phase

**Foundation:** Flutter project with §29 structure · design system as theme code · repository
interfaces · Drift with all 11 tables · Riverpod wiring · go_router shell · environment config ·
seeded mock data (~8 species, ~30 animals) · GitHub Actions CI running `flutter analyze` +
`flutter test`.

**Explore map:** `flutter_map` with tiles behind `TileProvider` · current location via geolocator
with permission flow · animal markers (photo, rarity ring, shadow, bounce-in) · clustering ·
animal detail bottom sheet · bottom nav shell with Explore live.

### Explicitly NOT in this phase

Camera/capture · real auth · Supabase · friends · notifications · badge logic · sharing · offline
sync · moderation. Deferred to Phases 1–9. The other three nav tabs render an intentional empty
state, not a broken screen.

### Definition of done

1. `flutter run` launches on the Android emulator (Pixel 7, API 36)
2. Map renders, centred on current location, matching the Section 1 look
3. ~30 mock animals render as markers with correct rarity rings
4. Markers cluster when zoomed out
5. Tapping a marker opens the detail bottom sheet
6. `flutter analyze` clean · `flutter test` green · CI passing
7. **No file under `lib/features/` imports Drift, flutter_map or geolocator** — enforced by an
   automated test, not by convention

---

## 4. Open items

| Item | Status |
|---|---|
| Protomaps region extract to bundle | Undecided — needs the user's target area |
| Fredoka/Nunito licensing | Both SIL OFL, free for commercial use — confirm at implementation |
| Supabase project details | User has an account; not needed until Phase 1 |

---

## 5. Deviations from process

The Superpowers brainstorming skill requires approval after each design section. Section 1 was
initially presented as a muted "field notebook" direction and was **rejected**, then revised to the
current playful/game-like direction. Section 2 was **approved with amendments** — the user
correctly identified that treating Supabase as a drop-in replacement for Drift was wrong, and that
MapTiler should not be a mandatory Phase 0 dependency. Both corrections are incorporated above.
