import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';

void main() {
  test('database opens with all 11 tables', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    expect(db.allTables.length, 11);
    await db.close();
  });
}
