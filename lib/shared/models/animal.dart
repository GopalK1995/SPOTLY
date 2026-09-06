import 'geo_point.dart';

class Animal {
  final String id, name, speciesId, photoUrl;
  final GeoPoint approxLocation;
  final int sightingCount;
  final DateTime lastSeenAt;

  /// Where this animal was discovered — "Basavanagudi". Null when the device
  /// had no connectivity at capture, which is ordinary rather than an error.
  final String? discoveryPlace;

  const Animal({
    required this.id,
    required this.name,
    required this.speciesId,
    required this.approxLocation,
    required this.photoUrl,
    required this.sightingCount,
    required this.lastSeenAt,
    this.discoveryPlace,
  });
}
