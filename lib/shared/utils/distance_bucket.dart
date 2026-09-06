import 'dart:math';

import '../models/geo_point.dart';

/// Great-circle distance in metres.
///
/// Moved here from `DriftAnimalRepository`, where it was private. The nearby
/// prompt needs the same maths, and two haversines is two things to get wrong.
double metresBetween(GeoPoint a, GeoPoint b) {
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

/// How far away something is, in words.
///
/// Never a number. Every animal's stored position is deliberately moved ~150m
/// by `approximate()`, and §22 requires that; a metre count derived from it
/// claims a precision the app does not have, and sends someone to the wrong
/// railing to look for a bird.
///
/// Each band is wider than the fuzzing, so the label stays true whichever way
/// the point was moved. The bands also meet exactly — one's max is the next
/// one's min — so no distance falls through.
enum DistanceBucket {
  rightNearby('Right nearby', 0, 300),
  aFewMinutes('A few minutes away', 300, 1000),
  underFiveKm('Under 5 km', 1000, 5000);

  const DistanceBucket(this.label, this.minMetres, this.maxMetres);

  final String label;
  final double minMetres;
  final double maxMetres;
}

/// The bucket for [metres], or null when it is too far to be worth a prompt.
DistanceBucket? bucketFor(double metres) {
  for (final b in DistanceBucket.values) {
    if (metres < b.maxMetres) return b;
  }
  return null;
}
