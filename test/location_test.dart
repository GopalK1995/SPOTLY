import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/geo_point.dart';

import 'fakes/fake_location_service.dart';

void main() {
  test('returns null when permission is denied', () async {
    final svc = FakeLocationService(
      granted: false,
      position: const GeoPoint(lat: 12.9716, lng: 77.5946),
    );
    expect(await svc.ensurePermission(), isFalse);
    expect(await svc.current(), isNull);
  });

  test('returns a position when granted', () async {
    final svc = FakeLocationService(
      granted: true,
      position: const GeoPoint(lat: 12.9716, lng: 77.5946),
    );
    expect(await svc.current(), const GeoPoint(lat: 12.9716, lng: 77.5946));
  });
}
