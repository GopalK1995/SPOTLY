import 'package:geolocator/geolocator.dart';
import 'package:spotly/shared/models/geo_point.dart';

import 'location_service.dart';

class GeolocatorLocationService implements LocationService {
  @override
  Future<bool> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    return p == LocationPermission.always || p == LocationPermission.whileInUse;
  }

  @override
  Future<GeoPoint?> current() async {
    if (!await ensurePermission()) return null;
    final pos = await Geolocator.getCurrentPosition();
    return GeoPoint(lat: pos.latitude, lng: pos.longitude);
  }
}
