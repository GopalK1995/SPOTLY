import 'package:spotly/shared/repositories/geofence_service.dart';

/// Records what the app asked the operating system to watch.
class FakeGeofenceService implements GeofenceService {
  /// The fences currently registered, as of the last [replaceAll].
  var registered = <GeofenceRequest>[];

  /// Whether [clear] has ever been called. The off switch asserts on this.
  bool cleared = false;

  /// Counted rather than flagged, so a test can tell one prompt from a
  /// prompt on every rebuild.
  int permissionRequests = 0;

  bool get permissionRequested => permissionRequests > 0;

  /// Whether background location is granted. False is the interesting case:
  /// the switch can stay on while the permission is revoked in system
  /// settings.
  bool granted;

  FakeGeofenceService({this.granted = true});

  @override
  Future<bool> hasPermission() async => granted;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return granted;
  }

  @override
  Future<void> replaceAll(List<GeofenceRequest> requests) async =>
      registered = List.of(requests);

  @override
  Future<void> clear() async {
    cleared = true;
    registered = [];
  }
}
