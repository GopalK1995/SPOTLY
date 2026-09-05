# Spotly — Phase 2: Explore Map Tiles — Design

**Date:** 2026-09-05
**Status:** Approved (Sections 1–3)
**Source of truth:** `Spotly_Complete_PRD.docx` — this refines it, never contradicts it.
**Builds on:** `2026-08-23-spotly-phase0-map-design.md`, `2026-08-24-spotly-phase1-auth-design.md`
**Scope:** Give the Explore map a real basemap. Nothing else.

---

## 0. Why this phase is not what the PRD says

The PRD defines Phase 2 as:

> **Phase 2 — Explore:** Map, current location, animal markers, clustering, animal detail bottom sheet.

**All five already exist.** Phase 0's spec deliberately included "the visible slice of Phase 2", and all
five were demonstrated working on the emulator during Phase 1 verification.

What remains is the gap Phase 0 left open and named: the tile provider points at
`http://localhost:8080`, a server that has never existed. Markers float on grey. The app is
functionally complete and looks broken.

So Phase 2 is scoped to exactly one thing: **make the map show a map.** Marker photos, the
bounce-in animation, and the recentre control were considered and deferred — the PRD puts polish
in Phase 9.

---

## 1. Decisions taken during brainstorming

| Question | Decision | Why |
|---|---|---|
| What should Phase 2 cover? | **Tiles only** | Its other four items already ship |
| Where do tiles come from? | **OpenFreeMap vector tiles over HTTP** | Free, no API key, no account, no quota |
| Self-hosted Protomaps? | **Blocked — verified** | See below |
| Style? | **Bright, with POI layers stripped** | Closest to the game-map brief; trimming stops it competing with markers |
| Where does the style live? | **Bundled asset** | Trimming requires owning the file; it also loads offline |

### Protomaps was chosen first, then proved impossible

Phase 0 picked Protomaps and the user reaffirmed it here. Dependency resolution killed it, and the
failure is worth recording so nobody retries it:

```
pmtiles <2.0.0  -> latlong2 ^0.9.0    but flutter_map 8.3.1 requires ^0.10.1
pmtiles >=2.0.0 -> protobuf ^6.0.0    but vector_tile_renderer requires protobuf ^3
```

> `because spotly depends on latlong2 ^0.10.1, pmtiles is incompatible with vector_map_tiles`

No version of `pmtiles` works with this map. Reaching it would mean downgrading `flutter_map` to
7.x and reworking the Phase 0 map view and clustering — far outside "tiles only".

This is the **same root cause** as the Phase 0 clustering conflict: `flutter_map` 8.x moved to
`latlong2` 0.10 and much of its plugin ecosystem has not followed. Treat any new `flutter_map`
plugin as guilty until `pub add --dry-run` proves otherwise.

### A bundled raster extract was also considered and rejected

It would have been offline and free, but bulk-downloading OSM raster tiles is exactly what the
OSMF policy cited in PRD §25 forbids. Producing them means running a rendering toolchain — more
work than the vector path, not less.

---

## 2. Architecture

### The interface changes shape, not its job

Raster tiles are described by a URL template. Vector tiles are described by a **style document**.

```dart
// lib/core/maps/tile_provider.dart — pure Dart, zero package imports
abstract interface class SpotlyTileProvider {
  /// Asset path of a MapLibre style document.
  String get styleAsset;
  String get attribution;
  int get maxZoom;
}
```

**It must stay vendor-free.** `lib/features/explore/explore_providers.dart` imports this type, so
the moment it references `vector_map_tiles`, Rule 1 is broken — and `architecture_test.dart` would
**not** catch it, because the offending import reads `package:spotly/core/...`, not
`package:vector_map_tiles`. Task 1 adds that ban, but the interface is what makes the ban true.

This is the second time the interface has paid for itself: swapping Protomaps for OpenFreeMap
touches `main.dart` and `core/maps/`, and no feature file at all.

### Where the async lives

Reading the style asset returns a `Future`; the map cannot draw until it resolves.

**Which API matters here.** `vector_map_tiles` documents two paths, and they are not interchangeable:

| Source | API |
|---|---|
| A style **URL** | `StyleReader(uri: ...).read()` — fetches and parses in one step |
| A style **bundled in the app** | `ThemeReader().read(jsonMap)` plus an explicit `TileProviders({...})` |

Section 3 bundles the style, so this phase uses **`ThemeReader`**, and names the tile source itself:

```dart
NetworkVectorTileProvider(
  urlTemplate: 'https://tiles.openfreemap.org/planet/{z}/{x}/{y}.pbf',
  maximumZoom: 14,   // the provider's max, not the map's -- vector tiles overzoom past it
)
```

That `maximumZoom: 14` is why `SpotlyTileProvider.maxZoom` keeps meaning what it meant: the map can
zoom well past 14, the tiles are just drawn larger.

A useful consequence of stripping POI layers: **sprites are only needed for icons.** With icons gone
the layer needs no sprite sheet, removing a second remote dependency.

That loading belongs in **`spotly_map_view.dart`** — already the only file importing `flutter_map`
(verified: it is the only one), already the boundary keeping it out of features. It gets a
`FutureBuilder`. Nothing above it learns that styles load asynchronously.

### Failure behaviour is the deliverable

Markers come from the local database. Tiles come from the internet.

> **Losing tiles must never lose markers.**

Style or tiles unavailable — aeroplane mode, OpenFreeMap down, dead wifi — the map renders exactly
what it renders today: markers on a plain background, fully interactive, detail sheets working,
plus a quiet note that map imagery is unavailable.

Not a graceful-degradation nicety. It is the difference between "the map looks plain" and "the app
is broken", and it is what makes shipping a beta rendering engine acceptable.

---

## 3. Styling

Phase 0's brief: *"stylised and saturated — bright greens for parks, clear blue water. A game map,
not a navigation app."*

The brief omits a conflict: the basemap is a **backdrop for the markers**. Animal markers with
rarity rings are the product. A label-dense basemap competes with them — which is why Pokémon GO's
map is deliberately stripped back.

**Base style: `bright`.** Of OpenFreeMap's six (Positron, Bright, Liberty, Dark, Fiord, 3D) it is
closest to the brief.

Then patched:

| Change | Why |
|---|---|
| Hide POI icons and labels (shops, banks, ATMs) | "Harley Davidson" competing with a legendary loris is the wrong hierarchy |
| Keep street names, parks, water, buildings | Orientation |
| Slightly desaturate roads | Lets rarity rings own the colour |

Patching is a script (`tool/build_map_style.dart`), not a hand-edit, so the asset can be
regenerated when upstream changes.

### Attribution is mandatory

`© OpenFreeMap © OpenMapTiles · Data from OpenStreetMap` must be visible on the map. ODbL licence
requirement, not a courtesy. The interface already carries `attribution`, so this is a value.

---

## 4. Verified facts

Read from the live OpenFreeMap instance on 2026-09-05, not from memory:

```
style:  https://tiles.openfreemap.org/styles/bright
tiles:  https://tiles.openfreemap.org/planet
fonts:  https://tiles.openfreemap.org/fonts/...   (remote glyphs)
layers: 119
```

Terms, quoted from openfreemap.org:

> "no limits on the number of map views or requests. There's no registration, no user database, no
> API keys, and no cookies"

Coverage was checked at the seeded location (12.9716, 77.5946). At zoom 15–16 central Bangalore
renders named streets (Kasturba Road, Vittal Mallya Road, Residency Road), neighbourhoods,
individual POIs (UB City, Mallya Hospital, Cubbon Park, Kanteerava stadium) and **building
footprints**.

**Coverage is OpenStreetMap's, not the server's.** Indian cities are well mapped; smaller towns
have roads and main POIs but patchier buildings; remote areas thinner still. Identical for any OSM
-derived provider.

---

## 5. Scope

### Files

| Path | Change |
|---|---|
| `lib/core/maps/tile_provider.dart` | *modify* — `urlTemplate` → `styleAsset` |
| `lib/core/maps/openfreemap_tile_provider.dart` | *create* |
| `lib/core/maps/protomaps_tile_provider.dart` | *delete* — points at a server that never existed |
| `assets/map/spotly_bright.json` | *create* — patched style |
| `tool/build_map_style.dart` | *create* — regenerates the asset |
| `lib/core/maps/spotly_map_view.dart` | *modify* — `VectorTileLayer`, style loading, fallback |
| `lib/main.dart` | *modify* — one override |
| `pubspec.yaml` | *modify* — `vector_map_tiles`, asset declaration |
| `test/tile_provider_test.dart` | *modify* — asserts `urlTemplate` today |
| `test/navigation_test.dart` | *modify* — constructs `ProtomapsTileProvider` |
| `test/widget_test.dart` | *modify* — constructs `ProtomapsTileProvider` |
| `test/onboarding_completion_test.dart` | *modify* — constructs `ProtomapsTileProvider` |
| `test/map_fallback_test.dart` | *create* |
| `test/architecture_test.dart` | *modify, Task 1* — **add** `package:vector_map_tiles` |

`explore_providers.dart` does not change.

**Deleting `ProtomapsTileProvider` breaks four test files, not one.** Caught in spec self-review by
grepping rather than assuming: `tile_provider_test`, `navigation_test`, `widget_test` and
`onboarding_completion_test` all construct it directly. Task 1 must fix all four or the suite goes
red for a reason unrelated to the work.

### Tasks — four

1. Interface, provider, style asset, build script, guard ban, Phase 0 test fix
2. Render vector tiles in `SpotlyMapView`
3. Fallback when style or tiles are unavailable
4. Device verification

### Definition of done

1. Map shows real Bangalore streets, parks and buildings at the seeded location
2. The 30 markers render on top, unchanged, still open their detail sheet
3. Attribution still visible on the map (already present via `RichAttributionWidget`)
4. **Aeroplane mode: markers still render and are tappable, no crash** — proven on device
5. Cached tiles still draw after a restart with network off
6. No file under `lib/features/` imports `package:vector_map_tiles`
7. `flutter analyze` clean · all tests green · no existing guard ban removed or weakened
8. APK builds, installs, runs
9. Panning at zoom 15–17 does not visibly stutter on the emulator

Item 4 is the phase's real deliverable.

### Not in this phase

Marker photos · pre-downloading tiles · self-hosting OpenFreeMap · replacing the hand-rolled
clustering.

**Correction made while planning:** an earlier draft listed the bounce-in animation and attribution
as missing. Both already exist — `AnimalMarker` animates with `Curves.elasticOut`, and
`SpotlyMapView` renders a `RichAttributionWidget`. Claimed from the design docs rather than read
from the code. The recentre control was genuinely absent and has since been pulled into scope.

### Added after Section 3: modern UI pass

The user asked for a more modern Explore screen, which reopens part of the deferral above. Four
real gaps, found by reading `explore_screen.dart`:

| Gap | Fix |
|---|---|
| Map sits inside a `SafeArea`, leaving a mint band under the status bar | Edge-to-edge map, insets applied to controls instead |
| No recentre-on-me control | Floating action button, offset clear of the nav bar |
| Detail sheet is fixed-height with no photo or rarity cue | Draggable sheet, photo header, rarity chip |
| Errors render raw Dart: `'Could not load the map: $error'` | Human copy with a retry action |

This adds Tasks 4 and 5. They are separable: rejecting them still leaves a working map.

---

## 6. Risks

| Risk | Assessment |
|---|---|
| `vector_map_tiles` is `9.0.0-beta.13` | A beta rendering the app's centrepiece. The latest **stable** is 8.0.0, published two years ago; pub resolved to a prerelease, which it only does when no stable release satisfies the constraints — i.e. no stable version supports `flutter_map` 8.x. Task 3 is the mitigation: failure degrades to today's state, not worse |
| OpenFreeMap is donation-funded with no SLA | If it disappears, the map greys out and the app keeps working. The interface makes swapping providers a one-file change |
| 119 style layers is heavy on low-end phones | Trimming POI layers helps legibility *and* performance — both goals pull the same way. Measured in Task 4, not assumed |
| Style mixes a raster Natural Earth source (z0–6) with vector tiles | `vector_map_tiles` may render only the vector half, leaving very-zoomed-out views sparse. Irrelevant at Spotly's zoom 14–17 |
| Remote glyphs and sprites | Even with cached tiles, street *labels* will not render offline. Geometry will |

---

## 7. Process record

Ran the Superpowers brainstorming skill, architectural path. Three clarifying questions were asked
one at a time. The second answer (self-hosted Protomaps) was **verified before designing around it**
and proved impossible, so the decision was re-opened rather than worked around quietly — the skill's
"hidden complexity upgrades the path" rule. Coverage and pricing claims were checked against the
live service rather than asserted from memory.
