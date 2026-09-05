import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/utils/approximate_location.dart';

const _exact = GeoPoint(lat: 12.9716, lng: 77.5946);

double _metres(GeoPoint a, GeoPoint b) {
  const r = 6371000.0;
  final dLat = (b.lat - a.lat) * pi / 180, dLng = (b.lng - a.lng) * pi / 180;
  final h =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(a.lat * pi / 180) *
          cos(b.lat * pi / 180) *
          sin(dLng / 2) *
          sin(dLng / 2);
  return 2 * r * asin(sqrt(h));
}

void main() {
  test('the result is never the exact position', () {
    expect(approximate(_exact, 'animal-1'), isNot(_exact));
  });

  test('the offset is roughly the documented distance', () {
    final d = _metres(_exact, approximate(_exact, 'animal-1'));
    expect(d, greaterThan(50));
    expect(d, lessThan(300));
  });

  test('the same animal always fuzzes to the same point', () {
    // Otherwise the pin wanders every time the map redraws, which looks like
    // a bug and quietly reveals the true centre by averaging.
    expect(approximate(_exact, 'animal-1'), approximate(_exact, 'animal-1'));
  });

  test('different animals fuzz in different directions', () {
    expect(
      approximate(_exact, 'animal-1'),
      isNot(approximate(_exact, 'animal-2')),
    );
  });

  test('re-reading one animal many times never reveals its true position', () {
    // The actual attack, and the reason the offset is derived from the seed
    // rather than Random(): watch one pin across 200 reads. With a random
    // bearing per call the average lands within ~10 m of the true point
    // (150 / sqrt(200)); with a per-animal bearing every read is identical,
    // so the average stays a full 150 m away.
    //
    // An earlier version of this test averaged 200 *different* animals, which
    // discriminates nothing: both implementations spread bearings roughly
    // uniformly across many seeds, so both drifted ~10 m and the naive one
    // passed.
    final points = List.generate(200, (_) => approximate(_exact, 'animal-1'));
    final avgLat =
        points.map((p) => p.lat).reduce((x, y) => x + y) / points.length;
    final avgLng =
        points.map((p) => p.lng).reduce((x, y) => x + y) / points.length;
    final drift = _metres(_exact, GeoPoint(lat: avgLat, lng: avgLng));
    expect(
      drift,
      greaterThan(100),
      reason: 'averaging repeated reads must not converge on the true point',
    );
  });

  test('works at the equator and at high latitude', () {
    for (final p in [
      const GeoPoint(lat: 0, lng: 0),
      const GeoPoint(lat: 71.0, lng: 25.0),
      const GeoPoint(lat: -33.9, lng: 151.2),
    ]) {
      final d = _metres(p, approximate(p, 'x'));
      expect(d, greaterThan(50), reason: 'at $p');
      expect(d, lessThan(300), reason: 'at $p');
    }
  });

  test('stays within valid coordinate bounds near the poles', () {
    final f = approximate(const GeoPoint(lat: 89.999, lng: 179.999), 'pole');
    expect(f.lat, inInclusiveRange(-90, 90));
    expect(f.lng, inInclusiveRange(-180, 180));
  });
}
