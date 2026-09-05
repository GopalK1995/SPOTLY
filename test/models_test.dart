import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/species.dart';

void main() {
  test('GeoPoint holds coordinates and compares by value', () {
    expect(
      const GeoPoint(lat: 12.9, lng: 77.6),
      const GeoPoint(lat: 12.9, lng: 77.6),
    );
  });

  test('Animal exposes the fields the map needs', () {
    final a = Animal(
      id: 'a1',
      name: 'Bruno',
      speciesId: 's1',
      approxLocation: const GeoPoint(lat: 12.9, lng: 77.6),
      photoUrl: 'assets/mock/dog1.jpg',
      sightingCount: 3,
      lastSeenAt: DateTime(2026, 8, 23),
    );
    expect(a.name, 'Bruno');
    expect(a.sightingCount, 3);
  });

  test('Species carries a rarity tier', () {
    const s = Species(
      id: 's1',
      name: 'Street Dog',
      category: 'Mammal',
      rarity: RarityTier.common,
      icon: 'dog',
    );
    expect(s.rarity, RarityTier.common);
  });
}
