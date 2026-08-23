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

