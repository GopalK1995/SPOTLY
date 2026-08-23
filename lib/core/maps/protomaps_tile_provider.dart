import 'tile_provider.dart';

/// Phase 0 default. No API key, no quota, works offline once the
/// .pmtiles extract is bundled. Swap this class to change providers —
/// nothing in lib/features/ knows which implementation is in use.
///
/// NOTE: `urlTemplate` currently points at a local tile server
/// (`localhost:8080`) that does not exist yet — no `.pmtiles` regional
/// extract has been downloaded or served. This is a deliberate Phase 0
/// placeholder: the abstraction and its contract are what matter now.
/// Serving real tiles is tracked separately (see spec's "Protomaps
/// region extract to bundle — Undecided").
class ProtomapsTileProvider implements SpotlyTileProvider {
  const ProtomapsTileProvider();

  @override
  String get urlTemplate => 'http://localhost:8080/tiles/{z}/{x}/{y}.png';

  @override
  String get attribution => '© OpenStreetMap contributors';

  @override
  int get maxZoom => 18;
}
