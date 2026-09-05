import 'dart:convert';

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
import 'package:vector_tile_renderer/vector_tile_renderer.dart' show Theme, ThemeReader;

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
  late final Future<Theme> _theme = _loadTheme();

  /// Reads the bundled MapLibre style and converts it to a renderer theme.
  ///
  /// `ThemeReader` (not `StyleReader`) because the style is an asset, not a
  /// URL. Sprites are deliberately absent: Task 1 stripped the POI icon
  /// layers, so nothing references a sprite sheet, and skipping it removes
  /// one more remote dependency.
  Future<Theme> _loadTheme() async {
    final raw = await rootBundle.loadString(widget.tileProvider.styleAsset);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return ThemeReader().read(json);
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
          FutureBuilder<Theme>(
            future: _theme,
            builder: (context, snapshot) {
              final theme = snapshot.data;
              // While loading (or on failure) the markers below still
              // render, so the map is usable before the basemap arrives
              // rather than blank.
              if (theme == null) return const SizedBox.shrink();
              return VectorTileLayer(
                theme: theme,
                tileProviders: TileProviders({
                  'openmaptiles': NetworkVectorTileProvider(
                    urlTemplate:
                        'https://tiles.openfreemap.org/planet/{z}/{x}/{y}.pbf',
                    // The provider's native maximum, not the map's. Vector
                    // tiles are drawn larger above this rather than
                    // stopping.
                    maximumZoom: 14,
                  ),
                }),
              );
            },
          ),
          RichAttributionWidget(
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
    final nextZoom =
        (_mapController.camera.zoom + 2).clamp(0, widget.tileProvider.maxZoom).toDouble();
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
        .map((a) => (
              animal: a,
              offset: camera.latLngToScreenOffset(
                  LatLng(a.approxLocation.lat, a.approxLocation.lng)),
            ))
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
            Builder(builder: (context) {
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
                    final avgLat = cluster
                            .map((c) => c.animal.approxLocation.lat)
                            .reduce((a, b) => a + b) /
                        cluster.length;
                    final avgLng = cluster
                            .map((c) => c.animal.approxLocation.lng)
                            .reduce((a, b) => a + b) /
                        cluster.length;
                    onClusterTap(LatLng(avgLat, avgLng));
                  },
                ),
              );
            }),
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
