import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/earned_badge.dart';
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

  @override
  Future<List<EarnedBadge>> badges(String userId) async {
    final summary = await this.summary(userId);

    final confirmations = await (_db.select(
      _db.sightings,
    )..where((s) => s.userId.equals(userId))).get();

    var birds = 0;
    for (final shelf in summary.shelves) {
      if (shelf.name == 'Bird') birds += shelf.animals.length;
    }

    final rare =
        (summary.rarity[RarityTier.rare] ?? 0) +
        (summary.rarity[RarityTier.epic] ?? 0) +
        (summary.rarity[RarityTier.legendary] ?? 0);

    // Phase 6: friends exist, so this badge has a real criterion --
    // confirmations on *their* animals. The first badge needing another
    // person's data, which is why it waited for this phase.
    //
    // Queried here rather than through DriftFriendRepository: this class
    // already holds the database and already reads four other tables, and
    // injecting a second repository would ripple through main.dart and every
    // test that constructs this one, for no difference in behaviour.
    final friendIds =
        (await (_db.select(
              _db.friends,
            )..where((f) => f.userId.equals(userId))).get())
            .map((f) => f.friendUserId)
            .toSet();

    final friendAnimalIds = friendIds.isEmpty
        ? const <String>{}
        : (await (_db.select(
                _db.animals,
              )..where((a) => a.createdBy.isIn(friendIds.toList()))).get())
              .map((a) => a.id)
              .toSet();

    final friendConfirmations = confirmations
        .where((s) => friendAnimalIds.contains(s.animalId))
        .length;

    // Progress per §20, evaluated in Dart. The `criteria` string on the badge
    // row is descriptive; parsing a mini-language would be inventing a feature
    // the PRD has not asked for.
    final progress = <String, (int, int, bool)>{
      'b-first-spot': (summary.discovered, 1, false),
      'b-collector': (summary.discovered, 25, false),
      'b-bird-watcher': (birds, 10, false),
      'b-rare-find': (rare, 1, false),
      'b-explorer': (summary.areasExplored, 5, false),
      'b-community-helper': (confirmations.length, 25, false),
      'b-friend-finder': (friendConfirmations, 10, false),
    };

    final defs = await _db.select(_db.badges).get();
    final dates = {
      for (final r in await (_db.select(
        _db.userBadges,
      )..where((b) => b.userId.equals(userId))).get())
        r.badgeId: r.earnedAt,
    };

    final out = <EarnedBadge>[];
    for (final def in defs) {
      // A badge the seed knows about but this code does not: locked, so it
      // renders as "not yet" rather than throwing.
      final (done, target, locked) = progress[def.id] ?? (0, 1, true);

      final badge = EarnedBadge(
        id: def.id,
        name: def.name,
        description: def.description,
        icon: def.icon,
        progress: done,
        target: target,
        locked: locked,
        earnedAt: dates[def.id],
      );

      // Stamp the moment, once. A plain insert guarded by the absence of a
      // date, not an upsert: an upsert would rewrite the original on every
      // read, and "earned 5 Sep" would quietly become "earned today".
      //
      // A read that writes is unusual and deserves saying so. The alternative
      // -- a separate "evaluate badges" call every screen must remember -- is
      // the kind of thing that gets forgotten, leaving every date null.
      if (badge.earned && dates[def.id] == null) {
        // Truncated to whole seconds because that is all the column holds:
        // Drift stores DateTime as a unix timestamp in seconds, so returning
        // a microsecond-precision value here would not match what the next
        // read brings back, and the badge's date would appear to change.
        final now = DateTime.fromMillisecondsSinceEpoch(
          DateTime.now().millisecondsSinceEpoch ~/ 1000 * 1000,
        );
        await _db
            .into(_db.userBadges)
            .insert(
              UserBadgesCompanion.insert(
                id: '$userId:${def.id}',
                userId: userId,
                badgeId: def.id,
                earnedAt: now,
              ),
            );
        out.add(badge.withDate(now));
        continue;
      }
      out.add(badge);
    }
    return out;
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
    createdBy: r.createdBy,
  );
}
