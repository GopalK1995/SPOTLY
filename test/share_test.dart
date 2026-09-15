import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/animal/animal_card_screen.dart';
import 'package:spotly/features/animal/share_providers.dart';
import 'package:spotly/features/animal/widgets/share_card.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/animal_profile.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/models/species.dart';

import 'fakes/fake_animal_repository.dart';
import 'fakes/fake_share_service.dart';

/// The coordinate that must never leave the device.
const _secret = GeoPoint(lat: 12.9716, lng: 77.5946);

/// Anything with four or more decimal places is a coordinate.
final _coordinate = RegExp(r'-?\d{1,3}\.\d{4,}');

const _streetDog = Species(
  id: 's1',
  name: 'Street Dog',
  category: 'Mammal',
  rarity: RarityTier.common,
  icon: 'dog',
  groupName: 'Dog',
);

Animal _bruno({String? place = 'Bengaluru'}) => Animal(
  id: 'a1',
  name: 'Bruno',
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: _secret,
  sightingCount: 7,
  lastSeenAt: DateTime(2026, 8, 29),
  discoveryPlace: place,
  createdBy: 'seed-u-arun',
);

AnimalProfile _profile({String? place = 'Bengaluru', int sightings = 7}) =>
    AnimalProfile(
      animal: _bruno(place: place),
      species: _streetDog,
      journey: [
        for (var i = 0; i < sightings; i++)
          JourneyEntry(
            sighting: Sighting(
              id: 's$i',
              animalId: 'a1',
              userId: 'u-a',
              location: _secret,
              health: HealthObservation.healthy,
              observedAt: DateTime(2026, 8, 23 + i),
            ),
            observerName: i == 0 ? 'Krishna' : 'Arun',
          ),
      ],
      discovererCount: 2,
      observations: {for (final o in HealthObservation.values) o: 0},
      characteristics: const [],
    );

/// The animal card, with a stubbed renderer so the offscreen render never runs
/// in a test.
Widget _screen(FakeShareService share, {required ShareCardRenderer renderer}) {
  final repo = FakeAnimalRepository();
  repo.profiles['a1'] = _profile();
  return ProviderScope(
    overrides: [
      animalRepositoryProvider.overrideWithValue(repo),
      shareServiceProvider.overrideWithValue(share),
      shareCardRendererProvider.overrideWithValue(renderer),
    ],
    child: const MaterialApp(home: AnimalCardScreen(animalId: 'a1')),
  );
}

void main() {
  test('the share text follows §23', () {
    final text = shareTextFor(_profile());
    expect(text, contains('SPOTLY'));
    expect(text, contains('BRUNO'));
    expect(text, contains('Discovered by Krishna'));
    expect(text, contains('Bengaluru'));
    expect(text, contains('7 sightings'));
    expect(text, contains('Discover life around you.'));
  });

  test('the share text contains no coordinate', () {
    // Definition of done item 10. This is the only artefact Spotly produces
    // that leaves the device.
    final text = shareTextFor(_profile());
    expect(text, isNot(contains('12.97')));
    expect(text, isNot(contains('77.59')));
    expect(
      _coordinate.hasMatch(text),
      isFalse,
      reason: 'a coordinate reached the share text: $text',
    );
  });

  test('an animal with no place omits the line rather than printing empty', () {
    // Captured offline. A lone pin with nothing after it looks broken.
    final text = shareTextFor(_profile(place: null));
    expect(text, contains('BRUNO'));
    expect(text, isNot(contains('📍')));
  });

  test('one sighting is singular', () {
    final text = shareTextFor(_profile(sightings: 1));
    expect(text, contains('1 sighting'));
    expect(text, isNot(contains('1 sightings')));
  });

  test('an animal nobody has claimed omits the discoverer line', () {
    // firstDiscoverer is null when the journey is empty.
    final text = shareTextFor(_profile(sightings: 0));
    expect(text, contains('BRUNO'));
    expect(text, isNot(contains('Discovered by')));
  });

  testWidgets('the rendered card shows no coordinate anywhere', (tester) async {
    // Not just the text: a Text widget holding a latitude would be baked into
    // the PNG. Asserted against the whole tree.
    await tester.pumpWidget(MaterialApp(home: ShareCard(profile: _profile())));
    await tester.pumpAndSettle();

    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join(' | ');

    expect(texts, contains('BRUNO'));
    expect(texts, contains('Bengaluru'));
    expect(
      _coordinate.hasMatch(texts),
      isFalse,
      reason: 'a coordinate reached the rendered card: $texts',
    );
  });

  testWidgets('the card carries the Spotly mark and the tagline', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: ShareCard(profile: _profile())));
    await tester.pumpAndSettle();

    expect(find.text('SPOTLY'), findsOneWidget);
    expect(find.text('Discover life around you.'), findsOneWidget);
    expect(find.text('BRUNO'), findsOneWidget);
  });

  testWidgets('sharing sends the text and the rendered image', (tester) async {
    final share = FakeShareService();
    await tester.pumpWidget(
      _screen(share, renderer: (_, {photo}) async => '/tmp/x.png'),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.ios_share));
    await tester.pumpAndSettle();

    expect(share.calls.single.text, contains('BRUNO'));
    expect(share.calls.single.imagePath, '/tmp/x.png');
  });

  testWidgets('a failed render still shares the text', (tester) async {
    // Definition of done item 9. The fallback is the contract, not a nicety:
    // an offscreen RepaintBoundary does not work on every device.
    final share = FakeShareService();
    await tester.pumpWidget(
      _screen(share, renderer: (_, {photo}) async => null),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.ios_share));
    await tester.pumpAndSettle();

    expect(share.calls.single.text, contains('BRUNO'));
    expect(share.calls.single.imagePath, isNull);
  });

  testWidgets('nothing shared contains a coordinate', (tester) async {
    // Item 10, at the seam where it actually leaves: what the service is
    // handed, not just what the card renders.
    final share = FakeShareService();
    await tester.pumpWidget(
      _screen(share, renderer: (_, {photo}) async => null),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.ios_share));
    await tester.pumpAndSettle();

    expect(_coordinate.hasMatch(share.calls.single.text), isFalse);
  });
}
