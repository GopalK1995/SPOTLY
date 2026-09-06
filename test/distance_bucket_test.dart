import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/utils/distance_bucket.dart';

void main() {
  test('the haversine matches a known distance', () {
    // Bengaluru City Railway Station to Lalbagh, about 4.3 km.
    const a = GeoPoint(lat: 12.9784, lng: 77.5726);
    const b = GeoPoint(lat: 12.9507, lng: 77.5848);
    expect(metresBetween(a, b), closeTo(3300, 600));
  });

  test('zero distance is zero, not NaN', () {
    const a = GeoPoint(lat: 12.9, lng: 77.5);
    expect(metresBetween(a, a), closeTo(0, 0.001));
  });

  test('buckets read as ranges, never as a measurement', () {
    expect(bucketFor(120)!.label, 'Right nearby');
    expect(bucketFor(500)!.label, 'A few minutes away');
    expect(bucketFor(3000)!.label, 'Under 5 km');
    expect(bucketFor(20000), isNull, reason: 'too far to be worth a prompt');
  });

  test('no bucket label contains a number of metres', () {
    // The point of bucketing: a count derived from a point deliberately moved
    // 150m claims a precision the app does not have.
    for (final m in [0.0, 50.0, 299.0, 301.0, 999.0, 1001.0, 4999.0]) {
      final label = bucketFor(m)!.label;
      expect(
        RegExp(r'\d+\s*m\b').hasMatch(label),
        isFalse,
        reason: '"$label" reads as a measurement',
      );
    }
  });

  test('a bucket is wider than the fuzzing that feeds it', () {
    // approximate() moves a point ~150m. A band narrower than that could
    // report "Right nearby" for something that is not, purely from the fuzz.
    const fuzzMetres = 150.0;
    for (final b in DistanceBucket.values) {
      expect(
        b.maxMetres - b.minMetres,
        greaterThan(fuzzMetres),
        reason: '${b.label} is narrower than the fuzzing',
      );
    }
  });

  test('the boundaries leave no gap', () {
    // A distance falling into no bucket would render nothing, with no
    // explanation for why.
    for (final m in [0.0, 299.9, 300.0, 999.9, 1000.0, 4999.9]) {
      expect(bucketFor(m), isNotNull, reason: '$m fell through');
    }
  });

  test('the bands are ordered and do not overlap', () {
    // Otherwise bucketFor's first match would depend on declaration order
    // rather than on the distance.
    final values = DistanceBucket.values;
    for (var i = 1; i < values.length; i++) {
      expect(values[i].minMetres, values[i - 1].maxMetres);
    }
  });
}
