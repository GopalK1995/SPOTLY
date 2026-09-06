import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/repositories/collection_repository.dart';

import 'app_database.dart';

class DriftCollectionRepository implements CollectionRepository {
  final AppDatabase _db;
  DriftCollectionRepository(this._db);

  /// Fixed shelf order, so the screen does not reshuffle between reads.
  /// "Other" last, because a catch-all at the top reads as the main event.
  static const _shelfOrder = ['Dog', 'Cat', 'Bird', 'Insect', 'Other'];

  static const _fallbackShelf = 'Other';

  @override
  Future<CollectionSummary> summary(String userId) async {
    final mine = await (_db.select(
      _db.animals,
    )..where((a) => a.createdBy.equals(userId))).get();

    final species = {
      for (final s in await _db.select(_db.speciesTable).get()) s.id: s,
    };

    final byShelf = <String, List<Animal>>{};
    final rarity = {for (final t in RarityTier.values) t: 0};
    final places = <String>{};

    for (final row in mine) {
      final sp = species[row.speciesId];

      // A migrated database that has not re-seeded has a null groupName, and a
      // species could be dropped by a later migration. Neither may drop an
      // animal off the screen.
      final shelf = (sp?.groupName?.trim().isNotEmpty ?? false)
          ? sp!.groupName!.trim()
          : _fallbackShelf;

      byShelf.putIfAbsent(shelf, () => []).add(_toModel(row));

      if (sp != null) {
        final tier = _tier(sp.rarity);
        rarity[tier] = rarity[tier]! + 1;
      }

      final place = row.discoveryPlace?.trim();
      if (place != null && place.isNotEmpty) places.add(place);
    }

    final shelves = [
      for (final name in _shelfOrder)
        if (byShelf.containsKey(name))
          Shelf(name: name, animals: byShelf.remove(name)!),
      // Anything the seed invents that _shelfOrder does not know about still
      // gets a shelf rather than vanishing. Sorted, so the order is stable.
      for (final name in byShelf.keys.toList()..sort())
        Shelf(name: name, animals: byShelf[name]!),
    ];

    return CollectionSummary(
      shelves: shelves,
      speciesCollected: mine.map((a) => a.speciesId).toSet().length,
      speciesTotal: species.length,
      rarity: rarity,
      places: places.toList()..sort(),
    );
  }

  /// `RarityTier.values.byName` throws on an unknown string. A row written by a
  /// future version must not take the collection down.
  static RarityTier _tier(String stored) {
    for (final t in RarityTier.values) {
      if (t.name == stored) return t;
    }
    return RarityTier.common;
  }

  /// `sightingCount` is deliberately passed as 0: the collection shows cards,
  /// not counts, and loading a per-animal count for a whole shelf would be a
  /// query per card. The animal card fetches its own.
  ///
  /// If a later phase shows a count on a collection card, it must add a
  /// grouped count query — **not** read this field.
  Animal _toModel(AnimalRow r) => Animal(
    id: r.id,
    name: r.name,
    speciesId: r.speciesId,
    approxLocation: GeoPoint(lat: r.approxLat, lng: r.approxLng),
    photoUrl: r.primaryPhoto,
    sightingCount: 0,
    lastSeenAt: r.lastSeenAt,
    discoveryPlace: r.discoveryPlace,
  );
}
