import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/auth/first_signin_handover.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/spotly_user.dart';

const _centre = GeoPoint(lat: 12.9716, lng: 77.5946);

Future<AppDatabase> _seeded() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  return db;
}

void main() {
  test('every seeded animal gets a journey', () async {
    // The reason this phase exists: 30 animals claiming 1-6 sightings each,
    // and not one sighting row between them.
    final db = await _seeded();
    final repo = DriftAnimalRepository(db);

    final animals = await repo.nearby(centre: _centre, radiusMetres: 50000);
    expect(animals, hasLength(30));

    for (final a in animals) {
      final p = await repo.profile(a.id);
      expect(p!.journey, isNotEmpty, reason: '${a.id} has no sightings');
    }

    await db.close();
  });

  test('seeded discoverers exist as user rows', () async {
    // Otherwise the card renders "Someone" under every backfilled sighting.
    final db = await _seeded();

    final users = await db.select(db.users).get();
    expect(users.length, greaterThanOrEqualTo(4));
    expect(users.every((u) => u.displayName.trim().isNotEmpty), isTrue);

    await db.close();
  });

  test('the card can name every backfilled observer, once signed in', () async {
    // The end that matters: not "user rows exist" but "no journey line reads
    // as a stranger".
    //
    // The handover runs first because that is the order the app runs them in.
    // seedIfEmpty attributes each discovery to the placeholder owner 'u1',
    // which has no user row of its own -- so before sign-in every animal's
    // first line reads "Someone found Bruno". That state is not reachable in
    // the app: authRedirect sends a signed-out user to /welcome, and no card
    // renders until the handover has claimed the seeded rows.
    final db = await _seeded();
    await FirstSignInHandover(db).run(
      SpotlyUser(
        id: 'sb-uuid-1',
        displayName: 'Krishna',
        createdAt: DateTime(2026, 8, 24),
      ),
    );
    final repo = DriftAnimalRepository(db);

    for (final a in await repo.nearby(centre: _centre, radiusMetres: 50000)) {
      final p = await repo.profile(a.id);
      for (final entry in p!.journey) {
        expect(
          entry.observerName,
          isNot('Someone'),
          reason: '${entry.sighting.id} points at a user row that is missing',
        );
      }
      expect(
        p.firstDiscoverer,
        isNot('Krishna'),
        reason:
            'Phase 5: seeded discoveries belong to seeded discoverers, '
            'not to whoever signs in first',
      );
    }

    await db.close();
  });

  test(
    'sightings by invented discoverers resolve without the handover',
    () async {
      // Separated from the test above so the two failure modes stay
      // distinguishable: a missing seed user row is a seed bug, an unnamed
      // discovery is a handover bug.
      final db = await _seeded();
      final repo = DriftAnimalRepository(db);

      var checked = 0;
      for (final a in await repo.nearby(centre: _centre, radiusMetres: 50000)) {
        for (final entry in (await repo.profile(a.id))!.journey) {
          if (!entry.sighting.userId.startsWith('seed-u-')) continue;
          checked++;
          expect(entry.observerName, isNot('Someone'));
        }
      }
      expect(
        checked,
        greaterThan(0),
        reason: 'no invented discoverer to check',
      );

      await db.close();
    },
  );

  test('every backfilled row is identifiable as seed data', () async {
    // Phase 8 must never upload invented people to Supabase. The id prefix is
    // the only thing that will distinguish them.
    final db = await _seeded();

    final sightings = await db.select(db.sightings).get();
    expect(sightings, isNotEmpty);
    expect(
      sightings.every((s) => s.id.startsWith('seed-')),
      isTrue,
      reason: 'an unmarked sighting is one Phase 8 would sync as real',
    );

    final seedUsers = (await db.select(db.users).get()).where(
      (u) => u.id.startsWith('seed-'),
    );
    expect(seedUsers.length, greaterThanOrEqualTo(4));

    await db.close();
  });

  test('the backfill is recorded in sync_state', () async {
    final db = await _seeded();

    final rows = await db.select(db.syncState).get();
    expect(rows.map((r) => r.entity), contains('seed_backfill'));

    await db.close();
  });

  test('seeding twice does not double the journeys', () async {
    final db = await _seeded();
    final before = (await db.select(db.sightings).get()).length;

    await seedIfEmpty(db);
    final after = (await db.select(db.sightings).get()).length;

    expect(after, before);
    await db.close();
  });

  test('the backfill is deterministic', () async {
    // Two fresh databases must produce identical histories, or a screenshot
    // taken today does not match the app tomorrow.
    Future<List<String>> fingerprint() async {
      final db = await _seeded();
      final rows = await db.select(db.sightings).get();
      final out =
          rows
              .map(
                (s) =>
                    '${s.id}|${s.animalId}|${s.userId}|'
                    '${s.observedAt.toIso8601String()}|${s.healthObservation}',
              )
              .toList()
            ..sort();
      await db.close();
      return out;
    }

    expect(await fingerprint(), await fingerprint());
  });

  test('a journey reads as a history, not a pile', () async {
    // Every sighting stamped with the same instant would render as a timeline
    // of identical dates.
    final db = await _seeded();
    final repo = DriftAnimalRepository(db);

    var checked = 0;
    for (final a in await repo.nearby(centre: _centre, radiusMetres: 50000)) {
      final journey = (await repo.profile(a.id))!.journey;
      if (journey.length < 2) continue;
      checked++;
      final dates = journey.map((e) => e.sighting.observedAt).toList();
      expect(
        dates.toSet(),
        hasLength(dates.length),
        reason: '${a.id} has sightings sharing a timestamp',
      );
    }
    expect(
      checked,
      greaterThan(0),
      reason: 'no multi-sighting animal to check',
    );

    await db.close();
  });

  test('every species sits on a shelf', () async {
    final db = await _seeded();
    final species = await db.select(db.speciesTable).get();
    expect(species, isNotEmpty);
    expect(
      species.every((s) => (s.groupName ?? '').isNotEmpty),
      isTrue,
      reason: 'a species with no group falls off the collection screen',
    );
    await db.close();
  });

  test('seeded animals belong to seeded discoverers', () async {
    // Section 1's decision: the collection contains only what you captured,
    // so nothing seeded may be attributed to the signed-in user.
    final db = await _seeded();
    final animals = await db.select(db.animals).get();
    expect(animals, hasLength(30));
    expect(
      animals.every((a) => a.createdBy.startsWith('seed-u-')),
      isTrue,
      reason: 'a seeded animal owned by anyone else lands in your collection',
    );
    await db.close();
  });

  test('nothing points at an owner with no user row', () async {
    final db = await _seeded();
    final ids = (await db.select(db.users).get()).map((u) => u.id).toSet();

    for (final a in await db.select(db.animals).get()) {
      expect(ids, contains(a.createdBy), reason: '${a.id} has a ghost owner');
    }
    for (final s in await db.select(db.sightings).get()) {
      expect(ids, contains(s.userId), reason: '${s.id} has a ghost observer');
    }
    await db.close();
  });

  test('seeded animals carry a place name', () async {
    final db = await _seeded();
    final animals = await db.select(db.animals).get();
    expect(
      animals.every((a) => (a.discoveryPlace ?? '').isNotEmpty),
      isTrue,
      reason: 'the Explorer badge counts distinct places',
    );
    expect(
      animals.map((a) => a.discoveryPlace).toSet().length,
      greaterThanOrEqualTo(5),
      reason: 'five distinct areas is the Explorer threshold',
    );
    await db.close();
  });

  test('the seven badge definitions are seeded', () async {
    final db = await _seeded();
    final badges = await db.select(db.badges).get();
    expect(badges, hasLength(7));
    expect(badges.every((b) => b.name.trim().isNotEmpty), isTrue);
    expect(badges.every((b) => b.criteria.trim().isNotEmpty), isTrue);
    await db.close();
  });
}
