import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';

import 'fakes/fake_animal_repository.dart';

void main() {
  final bruno = Animal(
    id: 'a1',
    name: 'Bruno',
    speciesId: 's1',
    approxLocation: const GeoPoint(lat: 12.9, lng: 77.6),
    photoUrl: 'x',
    sightingCount: 1,
    lastSeenAt: DateTime(2026),
  );

  test('byId returns the animal when present', () async {
    final repo = FakeAnimalRepository(animals: [bruno]);
    expect((await repo.byId('a1'))?.name, 'Bruno');
  });

  test('byId returns null when absent', () async {
    final repo = FakeAnimalRepository(animals: [bruno]);
    expect(await repo.byId('nope'), isNull);
  });
}
