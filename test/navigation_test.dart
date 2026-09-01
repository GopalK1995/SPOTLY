import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/maps/protomaps_tile_provider.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/main.dart';

import 'fakes/fake_animal_repository.dart';
import 'fakes/fake_location_service.dart';

void main() {
  testWidgets('shell shows four tabs and opens on Explore', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        animalRepositoryProvider.overrideWithValue(FakeAnimalRepository()),
        locationServiceProvider.overrideWithValue(FakeLocationService(granted: false)),
        tileProviderProvider.overrideWithValue(const ProtomapsTileProvider()),
      ],
      child: const SpotlyApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Explore'), findsWidgets);
    expect(find.text('Discoveries'), findsWidgets);
    expect(find.text('Friends'), findsWidgets);
    expect(find.text('Profile'), findsWidgets);
  });
}
