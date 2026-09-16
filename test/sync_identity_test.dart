import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/sync_identity.dart';

void main() {
  group('seeded animals', () {
    test('every id the seeder mints is recognised', () {
      // seedIfEmpty writes exactly a1..a30. Every one of them exists with the
      // same id on every install, so uploading any of them is a collision.
      for (var i = 1; i <= 30; i++) {
        expect(
          SyncIdentity.isSeedAnimal('a$i'),
          isTrue,
          reason: 'a$i is seeded on every device',
        );
      }
    });

    test('a real capture made before Phase 8 is NOT seeded', () {
      // Captures were 'a-<microseconds>'. They start with 'a' too, so a prefix
      // match would refuse to sync every discovery the user already made --
      // and would look exactly like sync simply not working yet.
      expect(SyncIdentity.isSeedAnimal('a-1789234567890123'), isFalse);
    });

    test('a UUID is not seeded', () {
      expect(
        SyncIdentity.isSeedAnimal('0f8fad5b-d9cb-469f-a165-70867728950e'),
        isFalse,
      );
    });
  });

  group('seeded users', () {
    test('the invented discoverers are recognised', () {
      for (final id in [
        'seed-u-arun',
        'seed-u-priya',
        'seed-u-rahul',
        'seed-u-meera',
      ]) {
        expect(SyncIdentity.isSeedUser(id), isTrue);
      }
    });

    test('a Supabase user id is not seeded', () {
      // Supabase ids are UUIDs, which cannot begin with 'seed-'.
      expect(
        SyncIdentity.isSeedUser('0f8fad5b-d9cb-469f-a165-70867728950e'),
        isFalse,
      );
      expect(SyncIdentity.isSeedUser('u-me'), isFalse);
    });
  });

  group('mustNotSync', () {
    test('refuses a seeded user', () {
      expect(SyncIdentity.mustNotSync(userId: 'seed-u-arun'), isTrue);
    });

    test('refuses a seeded animal', () {
      expect(SyncIdentity.mustNotSync(animalId: 'a12'), isTrue);
    });

    test('refuses a real user confirming a seeded animal', () {
      // The case either check alone would miss. Every seeded animal is
      // confirmable from the map, so this is the ordinary path, not an edge.
      expect(
        SyncIdentity.mustNotSync(userId: 'real-uuid', animalId: 'a12'),
        isTrue,
      );
    });

    test('refuses a seeded user owning a real-looking animal', () {
      expect(
        SyncIdentity.mustNotSync(
          userId: 'seed-u-arun',
          animalId: 'a-1789234567890123',
        ),
        isTrue,
      );
    });

    test('allows a real user and a real animal', () {
      // The whole feature. If this ever returns true, nothing syncs at all
      // and every other test here still passes.
      expect(
        SyncIdentity.mustNotSync(
          userId: '0f8fad5b-d9cb-469f-a165-70867728950e',
          animalId: 'a-1789234567890123',
        ),
        isFalse,
      );
    });

    test('allows when nothing is known', () {
      expect(SyncIdentity.mustNotSync(), isFalse);
    });
  });

  test('species reference ids are recognised', () {
    for (var i = 1; i <= 18; i++) {
      expect(SyncIdentity.isSeedSpecies('s$i'), isTrue);
    }
    expect(SyncIdentity.isSeedSpecies('s-custom'), isFalse);
  });
}
