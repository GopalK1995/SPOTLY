import 'package:spotly/shared/models/geo_point.dart';

abstract interface class LocationService {
  Future<bool> ensurePermission();
  Future<GeoPoint?> current();
}
