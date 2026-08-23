import 'package:spotly/core/location/location_service.dart';
import 'package:spotly/shared/models/geo_point.dart';

class FakeLocationService implements LocationService {
  final bool granted;
  final GeoPoint? position;
  FakeLocationService({required this.granted, this.position});

  @override
  Future<bool> ensurePermission() async => granted;
  @override
  Future<GeoPoint?> current() async => granted ? position : null;
}
