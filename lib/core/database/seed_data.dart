import 'dart:math';

import 'package:drift/drift.dart';

import 'app_database.dart';

/// `(id, name, taxonomic category, rarity, icon, collection shelf)`.
///
/// The shelf is separate from the category on purpose: a cow and a street dog
/// are both Mammals and belong apart in a field guide (PRD §18).
const _species = [
  ('s1', 'Street Dog', 'Mammal', 'common', 'dog', 'Dog'),
  ('s2', 'House Cat', 'Mammal', 'common', 'cat', 'Cat'),
  ('s3', 'House Crow', 'Bird', 'common', 'crow', 'Bird'),
  ('s4', 'Rock Pigeon', 'Bird', 'common', 'pigeon', 'Bird'),
  ('s5', 'Palm Squirrel', 'Mammal', 'uncommon', 'squirrel', 'Other'),
  ('s6', 'Garden Lizard', 'Reptile', 'uncommon', 'lizard', 'Other'),
  ('s7', 'Kingfisher', 'Bird', 'rare', 'kingfisher', 'Bird'),
  ('s8', 'Slender Loris', 'Mammal', 'legendary', 'loris', 'Other'),
  // Added in Phase 3 so every PRD section 11 category is reachable through a
  // *specific* species. The categories themselves (Dog, Bird, ...) carry no
  // rarity, and rarity is the game mechanic.
  ('s9', 'Indian Cow', 'Mammal', 'common', 'cow', 'Other'),
  ('s10', 'Goat', 'Mammal', 'common', 'goat', 'Other'),
  ('s11', 'Horse', 'Mammal', 'rare', 'horse', 'Other'),
  ('s12', 'Bonnet Macaque', 'Mammal', 'uncommon', 'monkey', 'Other'),
  ('s13', 'Grey Langur', 'Mammal', 'rare', 'langur', 'Other'),
  ('s14', 'Common Myna', 'Bird', 'common', 'myna', 'Bird'),
  ('s15', 'Rose-ringed Parakeet', 'Bird', 'uncommon', 'parakeet', 'Bird'),
  ('s16', 'Blue Tiger Butterfly', 'Insect', 'uncommon', 'butterfly', 'Insect'),
  ('s17', 'Other', 'Other', 'common', 'paw', 'Other'),
  // The only epic in the list. Before it there was none at all: RarityTier.epic
  // was defined, coloured and contrast-checked, but no species could ever carry
  // it, so that card stock existed only in the palette.
  ('s18', 'Small Indian Civet', 'Mammal', 'epic', 'civet', 'Other'),
];

const _names = [
  'Bruno',
  'Mishti',
  'Kalu',
  'Rani',
  'Simba',
  'Coco',
  'Bagheera',
  'Laddu',
  'Moti',
  'Chintu',
  'Pixel',
  'Ash',
  'Nimbu',
  'Toto',
  'Bubbles',
  'Rocky',
  'Zara',
  'Milo',
  'Pepper',
  'Juno',
  'Tara',
  'Oreo',
  'Kiwi',
  'Suzi',
  'Bolt',
  'Maya',
  'Chotu',
  'Nova',
  'Rio',
  'Dusty',
];

/// Invented discoverers, so an animal's journey reads like PRD §17's
/// "Bruno's Journey" rather than a single line.
///
/// The `seed-` prefix is load-bearing: it is how Phase 8 will exclude invented
/// people from sync. Nothing else marks them.
const _seedUsers = [
  ('seed-u-arun', 'Arun'),
  ('seed-u-priya', 'Priya'),
  ('seed-u-rahul', 'Rahul'),
  ('seed-u-meera', 'Meera'),
];

/// Real Bengaluru localities, assigned round-robin to seeded animals.
///
/// Hard-coded rather than geocoded: these coordinates are invented, and
/// calling a geocoder for demo data would be absurd. Six of them, so the
/// Explorer badge's five-area threshold is reachable from the seed alone.
const _seedPlaces = [
  'Basavanagudi',
  'Malleshwaram',
  'Indiranagar',
  'Jayanagar',
  'Koramangala',
  'Austin Town',
];

/// PRD §20, verbatim. `(id, name, description, icon, criteria)`.
///
/// `criteria` is descriptive only — Task 5 evaluates badges in Dart. Parsing a
/// criteria mini-language would be inventing a feature the PRD has not asked
/// for.
const _badges = [
  (
    'b-first-spot',
    'First Spot',
    'Your first discovery.',
    'star',
    'discoveries>=1',
  ),
  (
    'b-collector',
    'Collector',
    '25 discoveries.',
    'collection',
    'discoveries>=25',
  ),
  (
    'b-bird-watcher',
    'Bird Watcher',
    '10 birds discovered.',
    'bird',
    'group:Bird>=10',
  ),
  (
    'b-rare-find',
    'Rare Find',
    'A rare species discovered.',
    'sparkle',
    'rarity:rare>=1',
  ),
  (
    'b-explorer',
    'Explorer',
    'Discoveries in 5 different areas.',
    'map',
    'areas>=5',
  ),
  (
    'b-community-helper',
    'Community Helper',
    '25 sightings confirmed.',
    'hands',
    'confirmations>=25',
  ),
  (
    'b-friend-finder',
    'Friend Finder',
    '10 friend discoveries confirmed.',
    'people',
    'friends>=10',
  ),
];

/// One species per rarity tier, pinned to the first five seeded animals so
/// every card stock is reachable on a fresh install.
const _tierExemplars = [
  's1', // common      Street Dog
  's5', // uncommon    Palm Squirrel
  's7', // rare        Kingfisher
  's18', // epic       Small Indian Civet
  's8', // legendary   Slender Loris
];

/// Health states drawn for backfilled sightings, weighted toward healthy so
/// the card's observation bars do not read as an emergency on every animal.
const _weightedHealth = [
  'healthy',
  'healthy',
  'healthy',
  'healthy',
  'needsAttention',
  'injured',
  'notSure',
];

Future<void> seedIfEmpty(AppDatabase db) async {
  // Species are reconciled on every launch, NOT guarded by the emptiness
  // check below. Guarding them would mean anyone who installed before a new
  // species was added could never pick it: the early return would skip the
  // list forever.
  await db.batch((b) {
    for (final (id, name, cat, rarity, icon, shelf) in _species) {
      b.insert(
        db.speciesTable,
        SpeciesTableCompanion.insert(
          id: id,
          name: name,
          category: cat,
          rarity: rarity,
          icon: icon,
          groupName: Value(shelf),
        ),
        // The shelf must be written on the update path too, or an install that
        // migrates to version 2 gains the column and never fills it.
        onConflict: DoUpdate(
          (_) => SpeciesTableCompanion(
            name: Value(name),
            category: Value(cat),
            rarity: Value(rarity),
            icon: Value(icon),
            groupName: Value(shelf),
          ),
        ),
      );
    }
  });

  // Badge definitions are reconciled every launch for the same reason species
  // are: an install that predates Phase 5 would otherwise never receive them.
  await db.batch((b) {
    for (final (id, name, description, icon, criteria) in _badges) {
      b.insert(
        db.badges,
        BadgesCompanion.insert(
          id: id,
          name: name,
          description: description,
          icon: icon,
          criteria: criteria,
        ),
        onConflict: DoUpdate(
          (_) => BadgesCompanion(
            name: Value(name),
            description: Value(description),
            icon: Value(icon),
            criteria: Value(criteria),
          ),
        ),
      );
    }
  });

  // The animal seed stays guarded — re-seeding 30 demo animals on every
  // launch would bury the user's own discoveries.
  final existingAnimals = await db.select(db.animals).get();
  if (existingAnimals.isNotEmpty) return;

  final rnd = Random(20260823);
  final now = DateTime(2026, 8, 23);

  // How long each animal's journey is. Drawn here, in the same sequence
  // position the old `sightingCount` column occupied, so the seeded dataset
  // stays byte-identical to the one screenshots were taken against.
  //
  // The column itself is no longer written: `sightingCount` is derived from
  // the sightings table now, and a second copy of the same fact is exactly
  // what Phase 4 exists to remove.
  final journeyLengths = <int>[];

  // The discoverers go in first: the animals reference them, and an owner id
  // with no user row behind it is the ghost Phase 4 spent a task chasing.
  await db.batch((b) {
    for (final (id, name) in _seedUsers) {
      b.insert(
        db.users,
        UsersCompanion.insert(id: id, displayName: name, createdAt: now),
      );
    }
  });

  await db.batch((b) {
    for (var i = 0; i < 30; i++) {
      // The first five animals are pinned, one per tier; the rest are drawn.
      //
      // Adding the epic species above is what made that tier reachable at all.
      // This pinning is the weaker half of the fix and mutation testing says so
      // outright: unpin it and the tier-coverage test still passes, because
      // thirty uniform draws over eighteen species happen to cover all five
      // tiers under this particular RNG seed. That is the point. Coverage of a
      // five-way visual treatment held by coincidence is coverage that a
      // nineteenth species silently breaks, since a longer list re-rolls every
      // draw. Pinning makes it hold by construction instead.
      //
      // The draw still runs for every animal so the sequence position is held
      // and the remaining twenty-five keep their existing species.
      final drawn = _species[rnd.nextInt(_species.length)];
      final sp = i < _tierExemplars.length
          ? _species.firstWhere((s) => s.$1 == _tierExemplars[i])
          : drawn;
      b.insert(
        db.animals,
        AnimalsCompanion.insert(
          id: 'a${i + 1}',
          name: _names[i],
          speciesId: sp.$1,
          primaryPhoto: 'assets/mock/${sp.$5}.jpg',
          // A seeded discoverer, not the person who signs in. The collection
          // shows only what you captured yourself (Phase 5 §2), so seeded
          // animals must never land in it.
          createdBy: _seedUsers[i % _seedUsers.length].$1,
          approxLat: 12.9716 + (rnd.nextDouble() - 0.5) * 0.09,
          approxLng: 77.5946 + (rnd.nextDouble() - 0.5) * 0.09,
          lastSeenAt: now.subtract(Duration(hours: rnd.nextInt(240))),
          createdAt: now,
          discoveryPlace: Value(_seedPlaces[i % _seedPlaces.length]),
        ),
      );
      journeyLengths.add(1 + rnd.nextInt(6));
    }
  });

  // A journey per animal. The first sighting is the discovery itself, by the
  // same seeded person who owns the animal, so the card's "first discovered
  // by" and the animal's creator always agree. The rest are other people
  // finding it later.
  await db.batch((b) {
    for (var i = 0; i < 30; i++) {
      final animalId = 'a${i + 1}';
      final total = journeyLengths[i];

      for (var n = 0; n < total; n++) {
        // Spaced three days apart and running up to `now`, so a journey reads
        // as a history rather than a pile of identical dates.
        final observedAt = now.subtract(Duration(days: (total - n) * 3));
        b.insert(
          db.sightings,
          SightingsCompanion.insert(
            id: 'seed-sig-$animalId-$n',
            animalId: animalId,
            userId: n == 0
                ? _seedUsers[i % _seedUsers.length].$1
                : _seedUsers[rnd.nextInt(4)].$1,
            lat: 12.9716 + (rnd.nextDouble() - 0.5) * 0.09,
            lng: 77.5946 + (rnd.nextDouble() - 0.5) * 0.09,
            healthObservation: Value(
              _weightedHealth[rnd.nextInt(_weightedHealth.length)],
            ),
            // The discovery note becomes the card's characteristics bullets.
            notes: n == 0
                ? const Value('brown coat, alert eyes')
                : const Value.absent(),
            observedAt: observedAt,
            createdAt: observedAt,
          ),
        );
      }
    }
  });

  await db
      .into(db.syncState)
      .insertOnConflictUpdate(
        SyncStateCompanion.insert(
          entity: 'seed_backfill',
          lastSyncedAt: Value(DateTime.now()),
        ),
      );
}
