/// Describes where the basemap comes from. Pure Dart, zero package imports.
///
/// This MUST stay vendor-free: `lib/features/explore/explore_providers.dart`
/// imports this type, so a `vector_map_tiles` import here would breach Rule 1
/// while slipping past `test/architecture_test.dart` — the offending import
/// would read `package:spotly/core/...`, which the guard does not scan for.
///
/// Vector tiles are described by a style document rather than a URL template,
/// which is why this names an asset rather than a `{z}/{x}/{y}` template.
abstract interface class SpotlyTileProvider {
  /// Asset path of a MapLibre style document, e.g. `assets/map/....json`.
  String get styleAsset;

  /// Shown on the map. Required by the ODbL licence.
  String get attribution;

  /// Maximum zoom the *map* allows. Distinct from the tile source's own
  /// maximum — vector tiles are drawn larger past their native zoom.
  int get maxZoom;
}
