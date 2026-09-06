import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/geo_point.dart';

import 'fakes/fake_place_name_service.dart';

const _somewhere = GeoPoint(lat: 12.9, lng: 77.5);

void main() {
  test('a resolved place comes back as a locality', () async {
    final svc = FakePlaceNameService(place: 'Basavanagudi');
    expect(await svc.describe(_somewhere), 'Basavanagudi');
  });

  test('no connectivity yields null, not an exception', () async {
    // The common case in the field, not the exception. A capture must still
    // succeed.
    final svc = FakePlaceNameService(place: null);
    expect(await svc.describe(_somewhere), isNull);
  });

  test('a failing service yields null rather than throwing', () async {
    final svc = FakePlaceNameService(throws: true);
    await expectLater(svc.describe(_somewhere), completion(isNull));
  });
}
