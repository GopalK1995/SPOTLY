import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/maps/openfreemap_tile_provider.dart';

void main() {
  const p = OpenFreeMapTileProvider();

  test('names a bundled style asset, not a remote URL', () {
    expect(p.styleAsset, startsWith('assets/'));
    expect(p.styleAsset, endsWith('.json'));
  });

  test('credits OpenStreetMap — an ODbL requirement, not a courtesy', () {
    expect(p.attribution.toLowerCase(), contains('openstreetmap'));
    expect(p.attribution.toLowerCase(), contains('openfreemap'));
  });

  test('max zoom leaves room for street-level detail', () {
    expect(p.maxZoom, greaterThanOrEqualTo(18));
  });

  test('the style asset exists on disk and is valid JSON with layers', () {
    // Catches the case where the provider points at an asset nobody
    // generated — a failure that otherwise only shows as a blank map.
    final file = File(p.styleAsset);
    expect(
      file.existsSync(),
      isTrue,
      reason: 'run: dart run tool/build_map_style.dart',
    );

    final style = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    expect(style['layers'], isA<List>());
    expect((style['layers'] as List), isNotEmpty);
    expect(style['sources'], isA<Map>());
  });

  test('POI layers were stripped from the style', () {
    final style = jsonDecode(
      File(p.styleAsset).readAsStringSync(),
    ) as Map<String, dynamic>;
    final ids = (style['layers'] as List).map(
      (l) => (l as Map)['id'].toString().toLowerCase(),
    );

    expect(
      ids.where((id) => id.startsWith('poi')),
      isEmpty,
      reason: 'a shop directory competes with the animal markers',
    );
    // ...but orientation survives.
    expect(
      ids.any((id) => id.contains('road') || id.contains('highway')),
      isTrue,
    );
  });
}
