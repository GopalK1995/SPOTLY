# Spotly

Go outside. Spot something. Capture the moment. Build the map together.

A location-based discovery app that turns real animal encounters into a shared, map-based field
guide. You photograph an animal you find, name it, and place it on the map. Someone else walks the
same street later, finds the same animal, and confirms the sighting — so each animal builds a
profile from repeated real-world encounters.

Not a pet-care app, not adoption, not AI identification. Pokémon GO's discovery mechanics, real
animals.

---

## Status — Phases 0, 1 and 2 complete

The foundation, Google sign-in with onboarding, and a working Explore map are built. Capture,
animal profiles, collection and social are Phases 3–9 and are **not** implemented yet.

| | |
|---|---|
| Tests | 74 passing |
| `flutter analyze` | clean |
| Android APK | builds, installs, runs |

![Explore map](docs/screenshots/09-map-tiles.png)

Markers show rarity via their ring colour (green common → amber legendary), cluster when they
overlap, and open a detail sheet on tap. The basemap is OpenFreeMap vector tiles: free, no API key,
no quota.

When the basemap cannot load, the markers do not go with it:

![Offline map](docs/screenshots/10-map-offline.png)

## Running it

Requires **Flutter 3.47.1+** and **JDK 21**.

```bash
flutter pub get
flutter run
```

To build an Android APK:

```bash
flutter build apk --debug
```

## Architecture

Three layers, dependency arrow pointing one way only:

```
UI (widgets)
    ↓ watches
Riverpod providers        state, no I/O
    ↓ calls
Repository interfaces     pure Dart, zero package imports
    ↓ implemented by
Data sources              Drift, tiles, geolocator
```

### Two rules, both enforced

> **Feature code must never import infrastructure or vendor packages.** Files under `lib/features/`
> may depend only on domain models, repository interfaces, and Riverpod providers.

This is enforced by `test/architecture_test.dart`, not by convention. It is why the map widget
lives in `lib/core/maps/spotly_map_view.dart` and receives a `markerBuilder` callback — the feature
layer never imports `flutter_map`, and the map never imports the feature layer.

> **No mocking framework.** Every repository interface is tested through small hand-written fakes.

If a fake is awkward to write, the interface has leaked an implementation detail. It is a design
check disguised as a test convention.

### Layout

```
lib/
  core/         database (Drift), location, maps, theme
  features/     explore, discoveries, friends, profile
  shared/       models (pure Dart), repositories (interfaces)
  navigation/   go_router shell
```

## Stack

Flutter · Riverpod · Drift/SQLite · go_router · flutter_map · geolocator

Chosen to keep recurring cost at zero and every provider swappable. Supabase arrives in Phase 1 as
a *peer* of Drift behind a sync-aware repository — not as a replacement, because offline capture
must never lose a discovery.

## Known gaps

| Gap | Detail |
|---|---|
| **No street labels offline** | Cached tiles keep drawing without a network, but the style's glyphs are fetched remotely, so labels do not render offline. Geometry does. |
| **Map tiles are a beta renderer** | `vector_map_tiles 9.0.0-beta.13`. No stable release supports `flutter_map` 8.x. Mitigated: if it fails, the map degrades to markers on a plain background rather than breaking. |
| **Markers need nearby location** | Seed data is around Bangalore. On an emulator, set a mock location (`adb emu geo fix 77.5946 12.9716`) or no markers appear. |
| **Simple clustering** | `flutter_map_marker_cluster` requires `latlong2 ^0.9.1` while `flutter_map 8.3.1` requires `^0.10.1` — unresolvable. Clustering is hand-rolled greedy screen-distance grouping. |
| **`path_provider_android` pinned** | Pinned to 2.2.17; 2.3.x pulls in `package:jni`, whose native build fails against NDK 28. |
| **Mock photos absent** | Marker images fall back to a paw glyph via `errorBuilder`. |

## How this was built

Documented under `docs/superpowers/`:

- `specs/` — the design, approved section by section
- `plans/` — a nine-task implementation plan, each task ending in a testable deliverable
- `LEDGER.md` — every ruling made during execution, with its cost if wrong

Each task was implemented by a fresh agent working from its own brief, with tests written before
implementation and **mutation-checked** — deliberately broken to confirm they could fail. That check
caught four tests that passed regardless of whether the code worked.

## Licence

MIT
