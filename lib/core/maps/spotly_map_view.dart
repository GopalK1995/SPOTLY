import 'dart:convert';
import 'dart:io';

// `Theme` is hidden: `vector_map_tiles` exports its own `Theme` (a MapLibre
// renderer theme), which collides with the widget of the same name here.
// This file has no need of the Material one.
import 'package:flutter/material.dart' hide Theme;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
// `Theme`/`ThemeReader` live here, not in `vector_map_tiles`'s own barrel
// export — it depends on this package but does not re-export its types.
import 'package:vector_tile_renderer/vector_tile_renderer.dart'
    show Theme, ThemeReader;

import '../../shared/models/animal.dart';
import '../../shared/models/geo_point.dart';
import '../theme/app_colors.dart';
import 'tile_provider.dart';

/// The one file in this app allowed to import `flutter_map` or
/// `vector_map_tiles`.
///
/// A dumb, presentational widget: it takes plain data (a centre point, the
/// animals to show, a tile provider and a marker-builder callback) and
/// renders the stylised explore map. It owns no domain logic and knows
/// nothing about Drift, geolocator or repositories — `ExploreScreen` (under
/// `lib/features/`) watches Riverpod providers, resolves rarity tiers and
/// wire-taps, and hands this widget the results.
///
/// **Clustering:** `flutter_map_marker_cluster` does not resolve against
/// `flutter_map ^8.3.1` in this project (its latest release pins
/// `latlong2 ^0.9.1`, but flutter_map 8.3.1 requires `latlong2 ^0.10.1` —
/// verified with `flutter pub add flutter_map_marker_cluster --dry-run`,
/// which fails version solving). Rather than downgrade flutter_map, this
/// widget hand-rolls simple screen-distance clustering: markers whose
/// projected screen positions land within [clusterRadius] of one another at
/// the current zoom are grouped into a single numbered bubble.
class SpotlyMapView extends StatefulWidget {
  final GeoPoint centre;
  final List<Animal> animals;
  final SpotlyTileProvider tileProvider;

  /// Builds the widget shown for a single (non-clustered) animal — normally
  /// an `AnimalMarker` supplied by the feature layer, already wired with the
  /// tap handler and resolved rarity tier.
  final Widget Function(Animal animal) markerBuilder;

  final double initialZoom;
  final double clusterRadius;

  const SpotlyMapView({
    super.key,
    required this.centre,
    required this.animals,
    required this.tileProvider,
    required this.markerBuilder,
    this.initialZoom = 13,
    this.clusterRadius = 60,
  });

  @override
  State<SpotlyMapView> createState() => _SpotlyMapViewState();
}

class _SpotlyMapViewState extends State<SpotlyMapView> {
  final _mapController = MapController();

  // Resolved once here, never inside `build` — a future created in `build`
  // would restart on every frame.
  late final Future<_Basemap> _basemap = _loadBasemap();

  /// Reads the bundled MapLibre style, converts it to a renderer theme, and
  /// resolves the source's real tile URL.
  ///
  /// `ThemeReader` (not `StyleReader`) because the style is an asset, not a
  /// URL. Sprites are deliberately absent: Task 1 stripped the POI icon
  /// layers, so nothing references a sprite sheet, and skipping it removes
  /// one more remote dependency.
  ///
  /// **Why the tile URL is fetched rather than hardcoded.** The style's
  /// source names a TileJSON *document*, not a tile template:
  ///
  ///     "url": "https://tiles.openfreemap.org/planet"
  ///
  /// Fetching it yields the actual template, which carries a dated build
  /// segment:
  ///
  ///     https://tiles.openfreemap.org/planet/20260830_080001_pt/{z}/{x}/{y}.pbf
  ///
  /// That segment changes when OpenFreeMap rebuilds the planet, so a
  /// hardcoded URL renders a blank map from their next build onward — which
  /// is exactly how this was found: a cream background and no streets.
  /// `StyleReader` does this resolution automatically for remote styles;
  /// bundling the style is what makes it ours to do.
  ///
  /// **If tiles ever stop rendering after a URL change, clear the app's
  /// cache.** `VectorTileLayer` keeps a filesystem tile cache with a 30-day
  /// default TTL. While the URL above was wrong, that cache was poisoned,
  /// and afterwards the layer stopped calling the provider at all — a blank
  /// map with no errors and no network traffic. `adb shell pm clear
  /// tech.spotly.spotly` was what proved the fix worked.
  Future<_Basemap> _loadBasemap() async {
    final raw = await rootBundle.loadString(widget.tileProvider.styleAsset);
    final style = jsonDecode(raw) as Map<String, dynamic>;
    final theme = ThemeReader().read(style);

    // Find the one vector source and its TileJSON endpoint. Reading it from
    // the style rather than naming it here keeps the source key correct
    // even if the style is regenerated against a different provider.
    final sources = (style['sources'] as Map).cast<String, dynamic>();
    final vector = sources.entries.firstWhere(
      (e) => (e.value as Map)['type'] == 'vector',
      orElse: () => throw StateError('style has no vector source'),
    );
    final tileJsonUrl = (vector.value as Map)['url'] as String;

    return _Basemap(
      theme: theme,
      sourceKey: vector.key,
      urlTemplate: await _resolveTileUrl(tileJsonUrl),
    );
  }

  /// Fetches a TileJSON document and returns its first tile template.
  static Future<String> _resolveTileUrl(String tileJsonUrl) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(tileJsonUrl));
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException(
          'TileJSON returned ${response.statusCode}',
          uri: Uri.parse(tileJsonUrl),
        );
      }
      final body = jsonDecode(
        await response.transform(utf8.decoder).join(),
      ) as Map<String, dynamic>;
      final tiles = (body['tiles'] as List).cast<String>();
      if (tiles.isEmpty) {
        throw StateError('TileJSON listed no tile templates');
      }
      return tiles.first;
    } finally {
      client.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final centreLatLng = LatLng(widget.centre.lat, widget.centre.lng);

    return Container(
      color: AppColors.background,
      child: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: centreLatLng,
          initialZoom: widget.initialZoom,
          maxZoom: widget.tileProvider.maxZoom.toDouble(),
        ),
        children: [
          FutureBuilder<_Basemap>(
            future: _basemap,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                // Tiles are remote; markers are local. A missing basemap
                // (bad asset, aeroplane mode, OpenFreeMap down, or a failed
                // TileJSON fetch) must degrade to a plain background, never
                // to a broken screen.
                return const _BasemapUnavailableNotice();
              }
              final basemap = snapshot.data;
              // While loading, the markers below still render, so the map
              // is usable before the basemap arrives rather than blank.
              if (basemap == null) return const SizedBox.shrink();
              return VectorTileLayer(
                // The package default is `raster`, which rasterises vector
                // tiles into images. `vector` draws them directly, which is
                // what this style expects. Set while diagnosing a blank
                // basemap; the actual culprit turned out to be a poisoned
                // tile cache (see below), so this was not proven necessary —
                // it is kept because it is the correct mode for vector data.
                layerMode: VectorTileLayerMode.vector,
                theme: basemap.theme,
                tileProviders: TileProviders({
                  basemap.sourceKey: NetworkVectorTileProvider(
                    urlTemplate: basemap.urlTemplate,
                    // The provider's native maximum, not the map's. Vector
                    // tiles are drawn larger above this rather than
                    // stopping.
                    maximumZoom: 14,
                  ),
                }),
              );
            },
          ),
          // Bottom-LEFT, not the package default of bottom-right: the
          // Explore screen puts its recentre control in that corner, and
          // an obscured attribution is a licence problem, not a layout nit.
          RichAttributionWidget(
            alignment: AttributionAlignment.bottomLeft,
            attributions: [
              TextSourceAttribution(widget.tileProvider.attribution),
            ],
          ),
          _ClusteredMarkerLayer(
            animals: widget.animals,
            clusterRadius: widget.clusterRadius,
            markerBuilder: widget.markerBuilder,
            onClusterTap: _zoomInto,
          ),
        ],
      ),
    );
  }

  void _zoomInto(LatLng point) {
    final nextZoom = (_mapController.camera.zoom + 2)
        .clamp(0, widget.tileProvider.maxZoom)
        .toDouble();
    _mapController.move(point, nextZoom);
  }
}

/// Groups [animals] by on-screen proximity at the current camera position
/// and renders either a single marker (via [markerBuilder]) or a numbered
/// cluster bubble for each group.
class _ClusteredMarkerLayer extends StatelessWidget {
  final List<Animal> animals;
  final double clusterRadius;
  final Widget Function(Animal animal) markerBuilder;
  final void Function(LatLng point) onClusterTap;

  const _ClusteredMarkerLayer({
    required this.animals,
    required this.clusterRadius,
    required this.markerBuilder,
    required this.onClusterTap,
  });

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);

    final positioned = animals
        .map(
          (a) => (
            animal: a,
            offset: camera.latLngToScreenOffset(
              LatLng(a.approxLocation.lat, a.approxLocation.lng),
            ),
          ),
        )
        .toList();

    final clusters = _cluster(positioned, clusterRadius);

    return Stack(
      children: [
        for (final cluster in clusters)
          if (cluster.length == 1)
            Positioned(
              left: cluster.first.offset.dx - 28,
              top: cluster.first.offset.dy - 28,
              width: 56,
              height: 56,
              child: markerBuilder(cluster.first.animal),
            )
          else
            Builder(
              builder: (context) {
                final centroid = _centroid(cluster.map((c) => c.offset));
                const bubbleSize = 48.0;
                return Positioned(
                  left: centroid.dx - bubbleSize / 2,
                  top: centroid.dy - bubbleSize / 2,
                  width: bubbleSize,
                  height: bubbleSize,
                  child: _ClusterBubble(
                    count: cluster.length,
                    onTap: () {
                      final avgLat =
                          cluster
                              .map((c) => c.animal.approxLocation.lat)
                              .reduce((a, b) => a + b) /
                          cluster.length;
                      final avgLng =
                          cluster
                              .map((c) => c.animal.approxLocation.lng)
                              .reduce((a, b) => a + b) /
                          cluster.length;
                      onClusterTap(LatLng(avgLat, avgLng));
                    },
                  ),
                );
              },
            ),
      ],
    );
  }

  static Offset _centroid(Iterable<Offset> offsets) {
    var dx = 0.0, dy = 0.0;
    var n = 0;
    for (final o in offsets) {
      dx += o.dx;
      dy += o.dy;
      n++;
    }
    return Offset(dx / n, dy / n);
  }

  /// Simple greedy proximity clustering: for each not-yet-grouped point,
  /// gather every other ungrouped point within [radius] screen pixels into
  /// its group. Not a perfect union-find (a chain of near-adjacent points
  /// can end up split across groups), but fully adequate for "group markers
  /// that are visually on top of each other at this zoom level".
  static List<List<({Animal animal, Offset offset})>> _cluster(
    List<({Animal animal, Offset offset})> points,
    double radius,
  ) {
    final used = List<bool>.filled(points.length, false);
    final groups = <List<({Animal animal, Offset offset})>>[];

    for (var i = 0; i < points.length; i++) {
      if (used[i]) continue;
      used[i] = true;
      final group = [points[i]];
      for (var j = i + 1; j < points.length; j++) {
        if (used[j]) continue;
        if ((points[j].offset - points[i].offset).distance <= radius) {
          used[j] = true;
          group.add(points[j]);
        }
      }
      groups.add(group);
    }
    return groups;
  }
}

class _ClusterBubble extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const _ClusterBubble({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.secondary,
          border: Border.all(color: AppColors.surface, width: 3),
          boxShadow: [
            BoxShadow(
              color: AppColors.ink.withValues(alpha: 0.30),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          '$count',
          style: const TextStyle(
            color: AppColors.surface,
            fontWeight: FontWeight.w800,
            fontSize: 16,
          ),
        ),
      ),
    );
  }
}

/// Shown in place of the basemap when its style cannot load. Deliberately
/// small and non-blocking: the markers underneath remain the point of the
/// screen, and they still work.
class _BasemapUnavailableNotice extends StatelessWidget {
  const _BasemapUnavailableNotice();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        child: Container(
          // Inset from both edges so the pill can never run off-screen, and
          // centred text so a wrap reads as two balanced lines rather than
          // one orphaned word. Found on a 360dp-wide device, where the
          // unconstrained pill overflowed the right edge.
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            'Map imagery unavailable — your discoveries are still here',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.ink.withValues(alpha: 0.75),
            ),
          ),
        ),
      ),
    );
  }
}

/// Everything needed to draw the basemap: the parsed style theme, the source
/// key the style uses, and the tile template resolved from its TileJSON.
class _Basemap {
  final Theme theme;
  final String sourceKey;
  final String urlTemplate;

  const _Basemap({
    required this.theme,
    required this.sourceKey,
    required this.urlTemplate,
  });
}
