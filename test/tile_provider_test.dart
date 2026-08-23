import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/maps/protomaps_tile_provider.dart';

void main() {
  test('provider exposes a template, attribution and max zoom', () {
    const p = ProtomapsTileProvider();
    expect(p.urlTemplate, contains('{z}'));
    expect(p.urlTemplate, contains('{x}'));
    expect(p.urlTemplate, contains('{y}'));
    expect(p.attribution.toLowerCase(), contains('openstreetmap'));
    expect(p.maxZoom, greaterThanOrEqualTo(14));
  });
}
