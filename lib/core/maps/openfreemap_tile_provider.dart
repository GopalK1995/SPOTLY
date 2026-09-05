import 'tile_provider.dart';

/// OpenFreeMap: free, no API key, no account, no quota, no cookies.
///
/// Replaces `ProtomapsTileProvider`, which pointed at a `localhost:8080`
/// server that never existed. Protomaps itself is unreachable here: no
/// version of `pmtiles` resolves against `flutter_map 8.3.1` — see the
/// Phase 2 spec, section 1.
///
/// The style is bundled rather than fetched so it can be patched (POI layers
/// stripped) and so it loads without network. The *tiles* still come from
/// the network; `SpotlyMapView` handles their absence.
class OpenFreeMapTileProvider implements SpotlyTileProvider {
  const OpenFreeMapTileProvider();

  /// Vector tile endpoint named by the bundled style's `sources` block:
  /// https://tiles.openfreemap.org/planet
  @override
  String get styleAsset => 'assets/map/spotly_bright.json';

  @override
  String get attribution =>
      '© OpenFreeMap © OpenMapTiles · Data from OpenStreetMap';

  /// Tiles are native to zoom 14 and overzoomed above it, so the map can go
  /// well past the source's own maximum.
  @override
  int get maxZoom => 20;
}
