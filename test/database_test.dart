import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';

void main() {
  test('database opens with all 15 tables', () async {
    // A literal, not db.allTables.length compared to itself. The number is
    // the point: a table silently dropped from the @DriftDatabase list still
    // gives a database that opens perfectly and loses its data.
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    expect(db.allTables.length, 15);

    // Named, so the failure says WHICH table went missing rather than that a
    // count changed. sync_outbox is the one Phase 8 depends on.
    expect(
      db.allTables.map((t) => t.actualTableName),
      containsAll([
        'users',
        'species_table',
        'animals',
        // The gamification ledger. Losing reward_ledger silently would mean
        // a database that opens fine and has forgotten every XP anybody
        // earned, with no error anywhere.
        'reward_ledger',
        'daily_activity',
        'quests',
        'sightings',
        'badges',
        'user_badges',
        'friends',
        'sync_outbox',
        'sync_state',
      ]),
    );
    await db.close();
  });
}
