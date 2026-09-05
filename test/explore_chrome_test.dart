import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/maps/openfreemap_tile_provider.dart';
import 'package:spotly/core/maps/spotly_map_view.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/features/explore/explore_screen.dart';
import 'package:spotly/features/explore/widgets/recentre_button.dart';
import 'package:spotly/shared/models/geo_point.dart';

import 'fakes/fake_animal_repository.dart';
import 'fakes/fake_location_service.dart';

Widget _screen({required bool locationGranted}) => ProviderScope(
  overrides: [
    animalRepositoryProvider.overrideWithValue(FakeAnimalRepository()),
    locationServiceProvider.overrideWithValue(
      FakeLocationService(
        granted: locationGranted,
        position: const GeoPoint(lat: 12.9716, lng: 77.5946),
      ),
    ),
    tileProviderProvider.overrideWithValue(const OpenFreeMapTileProvider()),
  ],
  child: const MaterialApp(home: ExploreScreen()),
);

void main() {
  testWidgets('map runs edge to edge, not inset under the status bar', (
    tester,
  ) async {
    await tester.pumpWidget(_screen(locationGranted: true));
    await tester.pumpAndSettle();

    // A SafeArea wrapping the whole body is what produced the coloured band
    // above the map. Assert the absence of that ancestor rather than a
    // Scaffold flag: `extendBodyBehindAppBar` is inert on a Scaffold with no
    // AppBar, so asserting it would pass while proving nothing.
    expect(
      find.ancestor(
        of: find.byType(SpotlyMapView),
        matching: find.byType(SafeArea),
      ),
      findsNothing,
      reason: 'the map must reach the top of the screen',
    );
  });

  testWidgets('a recentre control is offered', (tester) async {
    await tester.pumpWidget(_screen(locationGranted: true));
    await tester.pumpAndSettle();

    expect(find.byType(RecentreButton), findsOneWidget);
  });

  testWidgets('recentre is hidden when location was denied', (tester) async {
    // Offering a control that cannot do its job is worse than not offering
    // it: with permission denied the map falls back to defaultCentre, and
    // "centre on me" has nowhere to go.
    await tester.pumpWidget(_screen(locationGranted: false));
    await tester.pumpAndSettle();

    expect(find.byType(RecentreButton), findsNothing);
  });

  testWidgets('errors are written for people, not for stack traces', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animalRepositoryProvider.overrideWithValue(
            ThrowingAnimalRepository(),
          ),
          locationServiceProvider.overrideWithValue(
            FakeLocationService(granted: false),
          ),
          tileProviderProvider.overrideWithValue(
            const OpenFreeMapTileProvider(),
          ),
        ],
        child: const MaterialApp(home: ExploreScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // The old screen rendered 'Could not load the map: $error', which shows
    // a user "Exception: no database" and offers them nothing to do.
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.text('The map is not loading'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
