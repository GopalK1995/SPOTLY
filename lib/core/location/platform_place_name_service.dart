import 'package:geocoding/geocoding.dart';

import '../../shared/models/geo_point.dart';
import '../../shared/repositories/place_name_service.dart';

/// Reverse-geocodes through the platform's own service — Android's `Geocoder`,
/// iOS's `CLGeocoder`. No API key, and no third-party service of our choosing.
///
/// Android's implementation needs connectivity despite being a platform API,
/// so null is the ordinary offline outcome rather than a failure.
class PlatformPlaceNameService implements PlaceNameService {
  /// Bounded, for the same reason Phase 4 bounded the location fix: a call
  /// that never returns is not caught by a null check.
  static const _timeout = Duration(seconds: 5);

  /// geocoding 5.0.0 is class-based. Earlier versions exposed
  /// `placemarkFromCoordinates` as a top-level function; this one does not,
  /// which the analyzer caught rather than the plan.
  PlatformPlaceNameService() : _geocoding = Geocoding();

  final Geocoding _geocoding;

  @override
  Future<String?> describe(GeoPoint point) async {
    try {
      final places = await _geocoding
          .placemarkFromCoordinates(point.lat, point.lng)
          .timeout(_timeout);

      for (final p in places) {
        // subLocality is the neighbourhood ("Basavanagudi"); locality is the
        // city. Prefer the finer one, fall back to the city, and never to the
        // street — §22 forbids anything that reads as an address.
        final sub = p.subLocality?.trim();
        if (sub != null && sub.isNotEmpty) return sub;

        final city = p.locality?.trim();
        if (city != null && city.isNotEmpty) return city;
      }
      return null;
    } catch (_) {
      // Offline, no platform geocoder, rate-limited, timed out. All the same
      // to the caller: no place name, and the capture continues.
      return null;
    }
  }
}
