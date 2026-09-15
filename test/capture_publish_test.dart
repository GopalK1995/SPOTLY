import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/widgets/spotly_button.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/capture/capture_draft.dart';
import 'package:spotly/features/capture/capture_providers.dart';
import 'package:spotly/features/capture/screens/capture_confirm_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/utils/approximate_location.dart';

import 'fakes/fake_animal_repository.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_location_service.dart';
import 'fakes/fake_photo_store.dart';
import 'fakes/fake_place_name_service.dart';

const _exact = GeoPoint(lat: 12.9716, lng: 77.5946);

final _user = SpotlyUser(
  id: 'u-1',
  displayName: 'Krishna',
  createdAt: DateTime(2026, 9, 1),
);

late FakeAnimalRepository repo;
late FakePhotoStore photos;
late FakePlaceNameService placeNames;

Widget _screen({
  Duration storeDelay = Duration.zero,
  String? place = 'Basavanagudi',
}) {
  repo = FakeAnimalRepository();
  photos = FakePhotoStore(delay: storeDelay);
  placeNames = FakePlaceNameService(place: place);
  return ProviderScope(
    overrides: [
      animalRepositoryProvider.overrideWithValue(repo),
      photoStoreProvider.overrideWithValue(photos),
      placeNameServiceProvider.overrideWithValue(placeNames),
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(initialUser: _user),
      ),
      locationServiceProvider.overrideWithValue(
        FakeLocationService(granted: true, position: _exact),
      ),
      captureDraftProvider.overrideWith(
        () => CaptureDraftNotifier(
          const CaptureDraft(
            photoPath: '/tmp/shot.jpg',
            speciesId: 's1',
            name: 'Bruno',
            health: HealthObservation.healthy,
          ),
        ),
      ),
    ],
    child: const MaterialApp(home: CaptureConfirmScreen()),
  );
}

void main() {
  testWidgets('publishing writes one animal and one sighting', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(repo.published, hasLength(1));
    expect(repo.published.single.animal.name, 'Bruno');
    expect(repo.published.single.sighting.userId, 'u-1');
    expect(repo.published.single.sighting.health, HealthObservation.healthy);
    expect(
      repo.published.single.sighting.animalId,
      repo.published.single.animal.id,
    );
  });

  testWidgets('the animal points at the stored photo, not the temp one', (
    tester,
  ) async {
    // Otherwise the photo vanishes the moment the OS clears its cache.
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(photos.saved, hasLength(1));
    expect(photos.saved.single.tempPath, '/tmp/shot.jpg');
    expect(photos.saved.single.id, repo.published.single.animal.id);
    expect(
      repo.published.single.animal.photoUrl,
      '/fake/photos/${repo.published.single.animal.id}.jpg',
    );
  });

  testWidgets('the exact position is never published', (tester) async {
    // PRD §25. The animal and its sighting must both carry the fuzzed point.
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    final published = repo.published.single;
    expect(published.animal.approxLocation, isNot(_exact));
    expect(published.sighting.location, isNot(_exact));
    expect(
      published.animal.approxLocation,
      approximate(_exact, published.animal.id),
    );
    expect(published.sighting.location, published.animal.approxLocation);
  });

  testWidgets('Publish disables itself while a publish is in flight', (
    tester,
  ) async {
    // The protection against creating two animals from one photo. An earlier
    // version of this test tapped twice with no pump between and asserted one
    // publish -- but two taps in the same frame do not both get delivered, so
    // it passed even with the in-method guard deleted. It proved nothing.
    //
    // What is actually testable, and what actually protects the user, is that
    // the button is disabled for the whole in-flight window. The
    // `if (_publishing) return` inside `_publish` is defence-in-depth for two
    // taps landing in one frame, which a widget test cannot stage.
    // A slow photo store, so the in-flight window is observable at all.
    await tester.pumpWidget(
      _screen(storeDelay: const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish'));
    await tester.pump(); // setState has run; the save is still in flight

    expect(
      tester.widget<SpotlyButton>(find.byType(SpotlyButton)).onPressed,
      isNull,
      reason: 'a second tap must not be able to start a second publish',
    );

    await tester.pumpAndSettle();
    expect(repo.published, hasLength(1));
  });

  testWidgets('a failed publish keeps the photo and says so', (tester) async {
    // The photo is the irreplaceable half. Telling someone their spot failed
    // while implying the picture is gone would be worse than the failure.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animalRepositoryProvider.overrideWithValue(
            ThrowingAnimalRepository(),
          ),
          photoStoreProvider.overrideWithValue(FakePhotoStore()),
          placeNameServiceProvider.overrideWithValue(
            FakePlaceNameService(place: 'Basavanagudi'),
          ),
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(initialUser: _user),
          ),
          locationServiceProvider.overrideWithValue(
            FakeLocationService(granted: true, position: _exact),
          ),
          captureDraftProvider.overrideWith(
            () => CaptureDraftNotifier(
              const CaptureDraft(
                photoPath: '/tmp/shot.jpg',
                speciesId: 's1',
                name: 'Bruno',
                health: HealthObservation.healthy,
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: CaptureConfirmScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(find.textContaining('photo is still here'), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
  });

  testWidgets('the discovery carries the place it was made in', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(repo.published.single.animal.discoveryPlace, 'Basavanagudi');
  });

  testWidgets('the place is resolved from the fuzzed point, not the exact one', (
    tester,
  ) async {
    // §22: a neighbourhood name derived from an already-fuzzed position cannot
    // become an address. Geocoding the exact fix would undo Phase 3's fuzzing.
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    final asked = placeNames.asked.single;
    final published = repo.published.single.animal.approxLocation;
    expect(asked.lat, published.lat);
    expect(asked.lng, published.lng);
    expect(asked.lat, isNot(_exact.lat), reason: 'the exact fix was fuzzed');
  });

  testWidgets('a discovery with no place still publishes', (tester) async {
    // Offline capture. The place is decoration; losing it must not lose the
    // animal.
    await tester.pumpWidget(_screen(place: null));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();

    expect(repo.published, hasLength(1));
    expect(repo.published.single.animal.discoveryPlace, isNull);
  });
}
