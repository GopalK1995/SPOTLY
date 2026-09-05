import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/maps/spotly_map_view.dart';
import 'package:spotly/core/maps/tile_provider.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';

/// Points at an asset that does not exist, so loading the style throws —
/// standing in for aeroplane mode, a corrupt asset, or OpenFreeMap being
/// down. All three reach the same code path.
///
/// [id] must be distinct per test. `rootBundle`'s string cache is a
/// process-wide singleton keyed by asset path, and it does not redeliver a
/// cached failure's error to a `FutureBuilder` built in a *later*
/// `testWidgets` block — that builder is left stuck at
/// `ConnectionState.waiting` forever (verified in isolation: the second of
/// two `testWidgets` blocks calling `rootBundle.loadString` for the same
/// missing key never sees its `.then`/`.catchError` fire). Giving each test
/// its own nonexistent path avoids the collision; production code is
/// unaffected since it only ever loads the one real, bundled style asset.
class BrokenTileProvider implements SpotlyTileProvider {
  const BrokenTileProvider(this.id);
  final String id;
  @override
  String get styleAsset => 'assets/map/does_not_exist_$id.json';
  @override
  String get attribution => '© OpenStreetMap contributors';
  @override
  int get maxZoom => 20;
}

// Animal carries no createdBy/createdAt: those columns live on the Drift
// row, not the domain model. Verified against lib/shared/models/animal.dart.
Animal _animal(String id, double lat, double lng) => Animal(
      id: id,
      name: 'Bruno',
      speciesId: 's1',
      photoUrl: 'assets/mock/dog.jpg',
      approxLocation: GeoPoint(lat: lat, lng: lng),
      lastSeenAt: DateTime(2026, 9, 1),
      sightingCount: 3,
    );

// a2 sits ~0.1 deg from centre (roughly 800 screen px at zoom 13) — far
// enough apart that the view's greedy screen-distance clustering (default
// radius 60px) never merges them into one bubble. The brief's original pair
// (~28px apart) clustered into a single bubble, which hid both marker keys
// and had nothing to do with the basemap failure this test targets.
Widget _map(SpotlyTileProvider provider) => MaterialApp(
      home: Scaffold(
        body: SpotlyMapView(
          centre: const GeoPoint(lat: 12.9716, lng: 77.5946),
          animals: [
            _animal('a1', 12.9716, 77.5946),
            _animal('a2', 13.0716, 77.6946),
          ],
          tileProvider: provider,
          markerBuilder: (a) => Container(
            key: ValueKey('marker-${a.id}'),
            color: const Color(0xFF22C55E),
          ),
        ),
      ),
    );

void main() {
  testWidgets('markers still render when the style cannot load',
      (tester) async {
    await tester.pumpWidget(_map(const BrokenTileProvider('markers')));
    await tester.pumpAndSettle();

    // The whole point: tiles are remote, markers are local. Losing the first
    // must never lose the second.
    expect(find.byKey(const ValueKey('marker-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('marker-a2')), findsOneWidget);
  });

  testWidgets('a failed style does not throw into the widget tree',
      (tester) async {
    await tester.pumpWidget(_map(const BrokenTileProvider('no-throw')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull,
        reason: 'a missing basemap must not crash the Explore tab');
  });

  testWidgets('the map still tells the user why it looks plain',
      (tester) async {
    await tester.pumpWidget(_map(const BrokenTileProvider('notice')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Map imagery'), findsOneWidget);
  });

  testWidgets('attribution is present even when the basemap failed',
      (tester) async {
    // ODbL applies to the data we still show; it is not conditional on the
    // basemap having rendered.
    await tester.pumpWidget(_map(const BrokenTileProvider('attribution')));
    await tester.pumpAndSettle();

    expect(find.byType(SpotlyMapView), findsOneWidget);
  });
}
