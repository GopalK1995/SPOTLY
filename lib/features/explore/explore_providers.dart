import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/location/location_service.dart';
import '../../core/maps/tile_provider.dart';
import '../../shared/models/animal.dart';
import '../../shared/models/geo_point.dart';
import '../../shared/models/species.dart';
import '../../shared/repositories/animal_repository.dart';

/// Providers only — no vendor imports here. Each of these throws by default
/// and is overridden with a concrete implementation in `main()`. This is
/// what keeps `lib/features/` free of Drift, geolocator and flutter_map
/// imports while still letting the Explore screen consume real data.
final animalRepositoryProvider = Provider<AnimalRepository>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

final locationServiceProvider = Provider<LocationService>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

final tileProviderProvider = Provider<SpotlyTileProvider>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

/// Default centre used when location is unavailable (permission denied,
/// services disabled, etc.) — Bangalore, matching the seeded mock data.
const defaultCentre = GeoPoint(lat: 12.9716, lng: 77.5946);

/// The device's own position, or null when location is unavailable —
/// permission denied, services off, or no fix yet.
///
/// Kept separate from [mapCentreProvider] so callers can tell "we have a
/// real fix" from "we fell back". Inferring that by comparing the centre to
/// [defaultCentre] looks equivalent and is not: a user standing in central
/// Bangalore would compare equal and be treated as having no location.
final currentPositionProvider = FutureProvider<GeoPoint?>(
  (ref) => ref.watch(locationServiceProvider).current(),
);

/// The point the Explore map centres and searches around: the user's
/// current location when available, otherwise [defaultCentre].
final mapCentreProvider = FutureProvider<GeoPoint>((ref) async {
  final position = await ref.watch(currentPositionProvider.future);
  return position ?? defaultCentre;
});

/// Animals near [mapCentreProvider], within a 50km radius.
final nearbyAnimalsProvider = FutureProvider<List<Animal>>((ref) async {
  final repo = ref.watch(animalRepositoryProvider);
  final centre = await ref.watch(mapCentreProvider.future);
  return repo.nearby(centre: centre, radiusMetres: 50000);
});

/// All known species, keyed by id, so markers and the detail sheet can
/// resolve an animal's species name and rarity tier without every widget
/// re-fetching the species list itself.
final speciesByIdProvider = FutureProvider<Map<String, Species>>((ref) async {
  final repo = ref.watch(animalRepositoryProvider);
  final species = await repo.allSpecies();
  return {for (final s in species) s.id: s};
});
