import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/geo_point.dart';

void main() {
  test(
    'seeding creates 8 species and 30 animals, and the repo reads them',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await seedIfEmpty(db);

      final repo = DriftAnimalRepository(db);
      expect((await repo.allSpecies()).length, 8);

      final near = await repo.nearby(
        centre: const GeoPoint(lat: 12.9716, lng: 77.5946),
        radiusMetres: 50000,
      );
      expect(near.length, 30);
      await db.close();
    },
  );

  test('seeding twice does not duplicate', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    await seedIfEmpty(db);
    expect((await DriftAnimalRepository(db).allSpecies()).length, 8);
    await db.close();
  });

  test('nearby() radius filter actually filters out distant animals', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    final repo = DriftAnimalRepository(db);

    // All seeded animals are scattered within ~5km of 12.9716, 77.5946, so a
    // point far away with a tiny radius should return far fewer than 30 —
    // this would still pass with a no-op filter unless we assert fewer here.
    final far = await repo.nearby(
      centre: const GeoPoint(lat: 0, lng: 0),
      radiusMetres: 100,
    );
    expect(far.length, lessThan(30));
    expect(far.length, 0);
    await db.close();
  });
}
