import 'geo_point.dart';

class Animal {
  final String id, name, speciesId, photoUrl;
  final GeoPoint approxLocation;
  final int sightingCount;
  final DateTime lastSeenAt;
  const Animal({
    required this.id,
    required this.name,
    required this.speciesId,
    required this.approxLocation,
    required this.photoUrl,
    required this.sightingCount,
    required this.lastSeenAt,
  });
}
