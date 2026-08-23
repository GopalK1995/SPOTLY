/// Describes what a tile source offers, without naming who provides it.
///
/// Nothing outside `lib/core/maps/` may depend on a concrete
/// implementation of this interface — swapping providers (Protomaps,
/// MapTiler, self-hosted) must be a one-line override here, never a
/// change to feature code. Kept free of any package import: pure Dart.
abstract interface class SpotlyTileProvider {
  /// The tile URL template, e.g. containing `{z}`, `{x}`, `{y}` placeholders.
  String get urlTemplate;

  /// Attribution text required to be displayed alongside the map.
  String get attribution;

  /// The maximum zoom level this provider supports.
  int get maxZoom;
}
