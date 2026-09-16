import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/sync_outbox_writer.dart';
import 'package:spotly/core/sync/outbox_drainer.dart';

/// What the fake transport was asked to send.
typedef Sent = ({String table, Map<String, Object?> row});

/// The writer and the database behind it: one test needs to reach past the
/// writer to forge a row no version of the app would ever produce.
({AppDatabase db, SyncOutboxWriter outbox}) _open() {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  addTearDown(db.close);
  return (db: db, outbox: SyncOutboxWriter(db));
}

Future<SyncOutboxWriter> _outbox() async => _open().outbox;

Future<void> _queueUsers(SyncOutboxWriter outbox, int n) async {
  for (var i = 1; i <= n; i++) {
    await outbox.user(
      id: 'u-$i',
      displayName: 'User $i',
      createdAt: DateTime(2026, 9, i),
    );
    // Distinct createdAt, or the ordering assertions pass by luck.
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('an empty outbox is a no-op', () async {
    final outbox = await _outbox();
    var calls = 0;

    final result = await OutboxDrainer(
      outbox: outbox,
      push: (_, _, {required insertOnly}) async => calls++,
    ).drain();

    expect(calls, 0);
    expect(result.idle, isTrue);
  });

  test('everything queued is sent, and leaves the queue', () async {
    final outbox = await _outbox();
    await _queueUsers(outbox, 3);
    final sent = <Sent>[];

    final result = await OutboxDrainer(
      outbox: outbox,
      push: (table, row, {required insertOnly}) async =>
          sent.add((table: table, row: row)),
    ).drain();

    expect(result.sent, 3);
    expect(await outbox.pending(), isEmpty);
    expect(sent.map((s) => s.table).toSet(), {'users'});
    expect(sent.map((s) => s.row['id']), ['u-1', 'u-2', 'u-3']);
  });

  test('each entity goes to its own table', () async {
    final outbox = await _outbox();
    await outbox.user(
      id: 'u-1',
      displayName: 'Krishna',
      createdAt: DateTime(2026, 9, 1),
    );
    await outbox.animal(
      id: 'a-1',
      name: 'Bruno',
      speciesId: 's1',
      createdBy: 'u-1',
      approxLat: 12.9,
      approxLng: 77.5,
      primaryPhoto: 'x',
      lastSeenAt: DateTime(2026, 9, 1),
      createdAt: DateTime(2026, 9, 1),
    );
    await outbox.sighting(
      id: 's-1',
      animalId: 'a-1',
      userId: 'u-1',
      lat: 12.9,
      lng: 77.5,
      observedAt: DateTime(2026, 9, 1),
      createdAt: DateTime(2026, 9, 1),
    );

    final sent = <Sent>[];
    await OutboxDrainer(
      outbox: outbox,
      push: (table, row, {required insertOnly}) async =>
          sent.add((table: table, row: row)),
    ).drain();

    expect(sent.map((s) => s.table).toSet(), {'users', 'animals', 'sightings'});
  });

  test('a failed row stays queued and the rest still go', () async {
    // One rejected row must not block the queue behind it.
    final outbox = await _outbox();
    await _queueUsers(outbox, 3);

    final result = await OutboxDrainer(
      outbox: outbox,
      push: (table, row, {required insertOnly}) async {
        if (row['id'] == 'u-2') throw StateError('duplicate key');
      },
    ).drain();

    expect(result.sent, 2);
    expect(result.failed, 1);

    final left = await outbox.pending();
    expect(left.single.entityId, 'u-2');
    expect(left.single.attempts, 1);
    expect(left.single.lastError, contains('duplicate key'));
  });

  test('losing the network stops the drain instead of burning attempts', () {
    // Marching through fifty rows offline costs every one of them an attempt,
    // and five drains would exhaust the whole queue's budget without a single
    // real rejection.
    return _outbox().then((outbox) async {
      await _queueUsers(outbox, 5);
      var calls = 0;

      final result = await OutboxDrainer(
        outbox: outbox,
        push: (_, _, {required insertOnly}) async {
          calls++;
          throw const SocketException('Failed host lookup');
        },
      ).drain();

      expect(result.offline, isTrue);
      expect(calls, 1, reason: 'it must give up after the first one');
      expect(await outbox.pending(), hasLength(5));
    });
  });

  test('a real rejection does NOT look like being offline', () async {
    final outbox = await _outbox();
    await _queueUsers(outbox, 3);

    final result = await OutboxDrainer(
      outbox: outbox,
      push: (_, row, {required insertOnly}) async {
        if (row['id'] == 'u-1') throw StateError('violates row-level security');
      },
    ).drain();

    expect(result.offline, isFalse);
    expect(result.sent, 2, reason: 'the drain carried on past the rejection');
  });

  test('a row that has failed too often stops being retried', () async {
    // It is never deleted -- the queue is ordered, and a permanently rejected
    // row that keeps being retried first would block everything behind it.
    final outbox = await _outbox();
    await _queueUsers(outbox, 1);
    final row = (await outbox.pending()).single;

    for (var i = 0; i < OutboxDrainer.maxAttempts; i++) {
      await outbox.markFailed(row.id, 'nope');
    }

    var calls = 0;
    final result = await OutboxDrainer(
      outbox: outbox,
      push: (_, _, {required insertOnly}) async => calls++,
    ).drain();

    expect(calls, 0);
    expect(result.idle, isTrue);
    expect(await outbox.pending(), hasLength(1), reason: 'still there');
  });

  test('an entity this build does not know is kept, not dropped', () async {
    // A downgrade, or a corrupted row. Deleting data because we cannot read
    // it is how a sync bug becomes a data-loss bug.
    final (:db, :outbox) = _open();
    await _queueUsers(outbox, 1);
    final row = (await outbox.pending()).single;

    // Rewritten to an entity no version has ever emitted.
    await db.customStatement(
      "UPDATE sync_outbox SET entity = 'wormhole' WHERE id = ?",
      [row.id],
    );

    final result = await OutboxDrainer(
      outbox: outbox,
      push: (_, _, {required insertOnly}) async =>
          throw StateError('must not be called'),
    ).drain();

    expect(result.failed, 1);
    expect(await outbox.pending(), hasLength(1));
    expect((await outbox.pending()).single.lastError, contains('wormhole'));
  });

  test('a sighting is pushed as an insert, not an upsert', () async {
    // The bug the real server found. An upsert on an existing row becomes an
    // UPDATE, and the sightings table deliberately has no UPDATE policy, so
    // every retry came back "new row violates row-level security policy
    // (USING expression)". Immutability and the drain contradicted each other.
    final (:db, :outbox) = _open();
    await outbox.sighting(
      id: 's-1',
      animalId: 'a-1',
      userId: 'u-1',
      lat: 12.9,
      lng: 77.5,
      observedAt: DateTime(2026, 9, 1),
      createdAt: DateTime(2026, 9, 1),
    );
    await outbox.user(
      id: 'u-1',
      displayName: 'Krishna',
      createdAt: DateTime(2026, 9, 1),
    );

    final calls = <({String table, bool insertOnly})>[];
    await OutboxDrainer(
      outbox: outbox,
      push: (table, row, {required insertOnly}) async =>
          calls.add((table: table, insertOnly: insertOnly)),
    ).drain();

    final sighting = calls.firstWhere((c) => c.table == 'sightings');
    final user = calls.firstWhere((c) => c.table == 'users');

    expect(sighting.insertOnly, isTrue, reason: 'a sighting never changes');
    expect(user.insertOnly, isFalse, reason: 'a profile can be edited');
  });
}

/// The shape of a dart:io SocketException, without importing dart:io into a
/// test that otherwise needs no platform.
class SocketException implements Exception {
  final String message;
  const SocketException(this.message);

  @override
  String toString() => 'SocketException: $message';
}
