import 'geo_point.dart';

class Animal {
  final String id, name, speciesId, photoUrl;
  final GeoPoint approxLocation;
  final int sightingCount;
  final DateTime lastSeenAt;

  /// Where this animal was discovered — "Basavanagudi". Null when the device
  /// had no connectivity at capture, which is ordinary rather than an error.
  final String? discoveryPlace;

  /// Who discovered it.
  ///
  /// Added in Phase 6 so the nearby prompt can tell whose animal it is.
  /// Nullable so every existing construction site still compiles — the same
  /// treatment [discoveryPlace] got in Phase 5.
  final String? createdBy;

  const Animal({
    required this.id,
    required this.name,
    required this.speciesId,
    required this.approxLocation,
    required this.photoUrl,
    required this.sightingCount,
    required this.lastSeenAt,
    this.discoveryPlace,
    this.createdBy,
  });
}
