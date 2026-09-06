import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/seed_data.dart';

/// The signed-in user these tests act as.
const me = 'u-me';

/// A seeded database plus a user row for [me].
///
/// Seeded deliberately: the 30 seeded animals must be present and must *not*
/// belong to [me], which is the Section 1 decision these tests exist to hold.
Future<AppDatabase> seededDbWithMe() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  await db
      .into(db.users)
      .insert(
        UsersCompanion.insert(
          id: me,
          displayName: 'Krishna',
          createdAt: DateTime(2026, 8, 1),
        ),
      );
  return db;
}

/// Records a discovery, bypassing the repository so the read path is exercised
/// in isolation from the write path.
Future<void> discover(
  AppDatabase db, {
  required String id,
  required String speciesId,
  String? place,
  String owner = me,
}) async {
  await db
      .into(db.animals)
      .insert(
        AnimalsCompanion.insert(
          id: id,
          name: id,
          speciesId: speciesId,
          primaryPhoto: 'assets/mock/dog.jpg',
          createdBy: owner,
          approxLat: 12.9,
          approxLng: 77.5,
          lastSeenAt: DateTime(2026, 9, 1),
          createdAt: DateTime(2026, 9, 1),
          discoveryPlace: Value(place),
        ),
      );
}
