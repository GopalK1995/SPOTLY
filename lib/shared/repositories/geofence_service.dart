import '../models/geo_point.dart';

/// One place worth waking the app for.
class GeofenceRequest {
  final String id;
  final GeoPoint centre;
  final double radiusMetres;

  const GeofenceRequest({
    required this.id,
    required this.centre,
    required this.radiusMetres,
  });
}

/// Hands a set of places to the operating system to watch.
///
/// The OS does the monitoring; nothing of ours runs until a boundary is
/// crossed. Chosen over a polling foreground service, which would mean a
/// permanent notification — and §21's line is "do not over-notify".
abstract interface class GeofenceService {
  /// Whether background location has been granted.
  Future<bool> hasPermission();

  /// Asks for background location, returning whether it was granted.
  Future<bool> requestPermission();

  /// Replaces every registered fence with [requests].
  ///
  /// Replace rather than add: the set is derived from your friends and your
  /// sightings, and both change. Adding would leak fences for animals you have
  /// already confirmed.
  Future<void> replaceAll(List<GeofenceRequest> requests);

  /// Removes every fence. Called when the switch goes off.
  Future<void> clear();
}
