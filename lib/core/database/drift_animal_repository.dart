import 'package:drift/drift.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/animal_profile.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/models/species.dart';
import 'package:spotly/shared/utils/distance_bucket.dart';
import 'package:spotly/shared/repositories/animal_repository.dart';

import 'app_database.dart';
import 'sync_outbox_writer.dart';

class DriftAnimalRepository implements AnimalRepository {
  final AppDatabase _db;
  late final SyncOutboxWriter _outbox = SyncOutboxWriter(_db);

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
            groupName: r.groupName,
          ),
        )
        .toList();
  }

  @override
  Future<Animal?> byId(String id) async {
    final r = await (_db.select(
      _db.animals,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (r == null) return null;

    final sightings = await (_db.select(
      _db.sightings,
    )..where((s) => s.animalId.equals(id))).get();
    return _toModel(r, sightings.length);
  }

  @override
  Future<List<Animal>> nearby({
    required GeoPoint centre,
    required double radiusMetres,
  }) async {
    final rows = await _db.select(_db.animals).get();
    final counts = await _sightingCounts();
    return rows
        .map((r) => _toModel(r, counts[r.id] ?? 0))
        .where((a) => metresBetween(centre, a.approxLocation) <= radiusMetres)
        .toList();
  }

  @override
  Future<Set<String>> animalsSightedBy(String userId) async {
    // Distinct animal ids, not sighting rows: someone who confirmed the same
    // animal four times is still one animal to skip.
    final q = _db.selectOnly(_db.sightings, distinct: true)
      ..addColumns([_db.sightings.animalId])
      ..where(_db.sightings.userId.equals(userId));
    final rows = await q.get();
    return {for (final r in rows) r.read(_db.sightings.animalId)!};
  }

  @override
  Future<AnimalProfile?> profile(String animalId) async {
    final row = await (_db.select(
      _db.animals,
    )..where((a) => a.id.equals(animalId))).getSingleOrNull();
    if (row == null) return null;

    final sightings =
        await (_db.select(_db.sightings)
              ..where((s) => s.animalId.equals(animalId))
              ..orderBy([(s) => OrderingTerm.asc(s.observedAt)]))
            .get();

    // One query for every observer, rather than one per sighting.
    final names = {
      for (final u in await _db.select(_db.users).get()) u.id: u.displayName,
    };

    final journey = sightings
        .map(
          (s) => JourneyEntry(
            sighting: _toSighting(s),
            // An id can outlive its user row -- sightings.userId has no
            // foreign key, and Phase 1's handover rewrote ownership once
            // already. A missing name must not take the card down.
            observerName: names[s.userId] ?? 'Someone',
          ),
        )
        .toList();

    // Every state present, including zeroes, so the card renders a full row.
    final observations = {for (final o in HealthObservation.values) o: 0};
    for (final s in sightings) {
      final o = _health(s.healthObservation);
      observations[o] = observations[o]! + 1;
    }

    Species? species;
    for (final sp in await allSpecies()) {
      if (sp.id == row.speciesId) species = sp;
    }

    return AnimalProfile(
      animal: _toModel(row, sightings.length),
      species: species,
      journey: journey,
      discovererCount: sightings.map((s) => s.userId).toSet().length,
      observations: observations,
      characteristics: _characteristics(sightings),
    );
  }

  @override
  Future<void> publish({
    required Animal animal,
    required Sighting sighting,
  }) async {
    // One transaction: a stranded animal with no sighting is worse than a
    // failed capture, because the failure is silent.
    //
    // One `now` for the whole transaction, so the animal, its first sighting
    // and both outbox rows agree on when this happened. Calling DateTime.now()
    // four times produces four slightly different answers, and the server
    // would order them by the wrong one.
    final now = DateTime.now();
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
              createdAt: now,
              discoveryPlace: Value(animal.discoveryPlace),
              // sightingCount is deliberately not written. It is derived from
              // the sightings table now, and a second copy of the same fact is
              // exactly what this phase exists to remove.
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
              createdAt: now,
            ),
          );

      // Inside the transaction, not after it. A capture that commits locally
      // and then loses signal must still be queued; one that rolls back must
      // not be. Outside, those two facts can disagree.
      await _outbox.animal(
        id: animal.id,
        name: animal.name,
        speciesId: animal.speciesId,
        createdBy: sighting.userId,
        approxLat: animal.approxLocation.lat,
        approxLng: animal.approxLocation.lng,
        primaryPhoto: animal.photoUrl,
        discoveryPlace: animal.discoveryPlace,
        lastSeenAt: animal.lastSeenAt,
        createdAt: now,
        // The discovery photo is this first sighting's photo.
        photoSightingId: sighting.photoPath == null ? null : sighting.id,
      );
      await _outbox.sighting(
        id: sighting.id,
        animalId: sighting.animalId,
        userId: sighting.userId,
        lat: sighting.location.lat,
        lng: sighting.location.lng,
        photo: sighting.photoPath,
        healthObservation: sighting.health.name,
        notes: sighting.note,
        observedAt: sighting.observedAt,
        createdAt: now,
      );

      // Last, so the queue's order puts the bytes after both rows.
      final photo = sighting.photoPath;
      if (photo != null) {
        await _outbox.photo(
          animalId: animal.id,
          sightingId: sighting.id,
          userId: sighting.userId,
          localPath: photo,
        );
      }
    });
  }

  @override
  Future<void> confirmSighting(Sighting sighting) async {
    await _db.transaction(() async {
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

      // `lastSeenAt` is the map's own copy of a fact the journey also holds.
      // Leaving it stale would recreate, in a second column, exactly the
      // inconsistency this phase exists to remove.
      await (_db.update(_db.animals)
            ..where((a) => a.id.equals(sighting.animalId)))
          .write(AnimalsCompanion(lastSeenAt: Value(sighting.observedAt)));

      // The sighting is queued; the animal is NOT.
      //
      // Confirming someone else's animal does not make it yours, and the
      // server's update policy would reject the push anyway. Queuing it would
      // fill the outbox with rows that can only ever fail.
      await _outbox.sighting(
        id: sighting.id,
        animalId: sighting.animalId,
        userId: sighting.userId,
        lat: sighting.location.lat,
        lng: sighting.location.lng,
        photo: sighting.photoPath,
        healthObservation: sighting.health.name,
        notes: sighting.note,
        observedAt: sighting.observedAt,
        createdAt: DateTime.now(),
      );

      final photo = sighting.photoPath;
      if (photo != null) {
        await _outbox.photo(
          animalId: sighting.animalId,
          sightingId: sighting.id,
          userId: sighting.userId,
          localPath: photo,
        );
      }
    });
  }

  Animal _toModel(AnimalRow r, int sightingCount) => Animal(
    id: r.id,
    name: r.name,
    speciesId: r.speciesId,
    approxLocation: GeoPoint(lat: r.approxLat, lng: r.approxLng),
    photoUrl: r.primaryPhoto,
    sightingCount: sightingCount,
    lastSeenAt: r.lastSeenAt,
    discoveryPlace: r.discoveryPlace,
    createdBy: r.createdBy,
  );

  /// One grouped pass for the whole map, rather than a count query per animal.
  ///
  /// The stored `animals.sightingCount` column is no longer read anywhere: it
  /// claimed 100 sightings against 1 real row before this phase. It stays in
  /// the schema unread rather than forcing a migration for a dead value.
  Future<Map<String, int>> _sightingCounts() async {
    final counts = <String, int>{};
    for (final s in await _db.select(_db.sightings).get()) {
      counts[s.animalId] = (counts[s.animalId] ?? 0) + 1;
    }
    return counts;
  }

  /// PRD §12 shows characteristics as bullets; Phase 3 captured one free-text
  /// field hinted as "brown coat, bent left ear, blue collar". Splitting that
  /// on commas reads exactly as §12 shows, from data that already exists.
  ///
  /// The discovery note, not the newest — characteristics describe the animal,
  /// and the first observer is the one who described it.
  static List<String> _characteristics(List<SightingRow> sightings) {
    for (final s in sightings) {
      final note = s.notes;
      if (note == null || note.trim().isEmpty) continue;
      return note
          .split(',')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList();
    }
    return const [];
  }

  /// `package:collection`'s `firstWhereOrNull` would be the obvious tool here,
  /// but it is not a declared dependency and importing it directly trips
  /// `depend_on_referenced_packages` — the lint that already bit Phase 1.
  static HealthObservation _health(String? stored) {
    for (final v in HealthObservation.values) {
      if (v.name == stored) return v;
    }
    // A row written before §14's states settled, or by a future version.
    // `notSure` is the honest reading of "we do not know".
    return HealthObservation.notSure;
  }

  Sighting _toSighting(SightingRow r) => Sighting(
    id: r.id,
    animalId: r.animalId,
    userId: r.userId,
    photoPath: r.photo,
    location: GeoPoint(lat: r.lat, lng: r.lng),
    health: _health(r.healthObservation),
    note: r.notes,
    observedAt: r.observedAt,
  );
}
