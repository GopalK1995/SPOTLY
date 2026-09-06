import '../models/geo_point.dart';

/// Turns a coordinate into a human place name — "Basavanagudi".
///
/// Pure Dart so feature code and tests can use it; the geocoding package lives
/// behind the implementation in `core/`.
abstract interface class PlaceNameService {
  /// The locality for [point], or null when it cannot be resolved.
  ///
  /// **Never throws.** A place name is decoration on a discovery, and a
  /// capture must succeed with or without one.
  Future<String?> describe(GeoPoint point);
}
