import 'dart:math';

import '../models/geo_point.dart';

/// How far a published coordinate sits from the real one.
const approximateOffsetMetres = 150.0;

/// Returns a coordinate near [exact] but never equal to it.
///
/// PRD §25 requires public locations to be approximate. The exact position is
/// never stored anywhere — an approximation you can reverse is not one, and
/// keeping the true coordinate "just in case" is how location data leaks.
///
/// The offset is derived from [seed] (the animal's id) rather than a random
/// number, for two reasons:
///
///  * the pin must not wander between reads, which would look like a bug;
///  * a per-read random offset averages back to the true position given
///    enough samples, which defeats the whole point. A fixed offset per
///    animal does not.
GeoPoint approximate(GeoPoint exact, String seed) {
  // A stable angle in [0, 2π) derived from the seed.
  final bearing = (seed.hashCode.abs() % 3600) / 3600 * 2 * pi;

  const metresPerDegreeLat = 111320.0;
  final dLat = approximateOffsetMetres * cos(bearing) / metresPerDegreeLat;

  // Longitude degrees shrink towards the poles. Clamped so the divisor cannot
  // reach zero at 90°, which would send the offset to infinity.
  final latRadians = exact.lat * pi / 180;
  final metresPerDegreeLng = max(
    metresPerDegreeLat * cos(latRadians).abs(),
    1.0,
  );
  final dLng = approximateOffsetMetres * sin(bearing) / metresPerDegreeLng;

  return GeoPoint(
    lat: (exact.lat + dLat).clamp(-90.0, 90.0),
    lng: _wrapLongitude(exact.lng + dLng),
  );
}

/// Keeps longitude in [-180, 180] across the antimeridian.
double _wrapLongitude(double lng) {
  var l = lng;
  while (l > 180) {
    l -= 360;
  }
  while (l < -180) {
    l += 360;
  }
  return l;
}
