import 'dart:math';

import 'package:drift/drift.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/models/species.dart';
import 'package:spotly/shared/repositories/animal_repository.dart';

import 'app_database.dart';

class DriftAnimalRepository implements AnimalRepository {
  final AppDatabase _db;
  DriftAnimalRepository(this._db);

  @override
  Future<List<Species>> allSpecies() async {
    final rows = await _db.select(_db.speciesTable).get();
    return rows
        .map(
          (r) => Species(
            id: r.id,
            name: r.name,
            category: r.category,
            icon: r.icon,
            rarity: RarityTier.values.byName(r.rarity),
          ),
        )
        .toList();
  }

  @override
  Future<Animal?> byId(String id) async {
    final r = await (_db.select(
      _db.animals,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return r == null ? null : _toModel(r);
  }

  @override
  Future<List<Animal>> nearby({
    required GeoPoint centre,
    required double radiusMetres,
  }) async {
    final rows = await _db.select(_db.animals).get();
    return rows
        .map(_toModel)
        .where((a) => _metres(centre, a.approxLocation) <= radiusMetres)
        .toList();
  }

  @override
  Future<void> publish({
    required Animal animal,
    required Sighting sighting,
  }) async {
    // One transaction: a stranded animal with no sighting is worse than a
    // failed capture, because the failure is silent.
    await _db.transaction(() async {
      await _db
          .into(_db.animals)
          .insert(
            AnimalsCompanion.insert(
              id: animal.id,
              name: animal.name,
              speciesId: animal.speciesId,
              primaryPhoto: animal.photoUrl,
              createdBy: sighting.userId,
              approxLat: animal.approxLocation.lat,
              approxLng: animal.approxLocation.lng,
              lastSeenAt: animal.lastSeenAt,
              createdAt: DateTime.now(),
              sightingCount: Value(animal.sightingCount),
            ),
          );

      await _db
          .into(_db.sightings)
          .insert(
            SightingsCompanion.insert(
              id: sighting.id,
              animalId: sighting.animalId,
              userId: sighting.userId,
              photo: Value(sighting.photoPath),
              lat: sighting.location.lat,
              lng: sighting.location.lng,
              healthObservation: Value(sighting.health.name),
              notes: Value(sighting.note),
              observedAt: sighting.observedAt,
              createdAt: DateTime.now(),
            ),
          );
    });
  }

  Animal _toModel(AnimalRow r) => Animal(
    id: r.id,
    name: r.name,
    speciesId: r.speciesId,
    approxLocation: GeoPoint(lat: r.approxLat, lng: r.approxLng),
    photoUrl: r.primaryPhoto,
    sightingCount: r.sightingCount,
    lastSeenAt: r.lastSeenAt,
  );

  static double _metres(GeoPoint a, GeoPoint b) {
    const r = 6371000.0;
    final dLat = (b.lat - a.lat) * pi / 180, dLng = (b.lng - a.lng) * pi / 180;
    final h =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(a.lat * pi / 180) *
            cos(b.lat * pi / 180) *
            sin(dLng / 2) *
            sin(dLng / 2);
    return 2 * r * asin(sqrt(h));
  }
}
