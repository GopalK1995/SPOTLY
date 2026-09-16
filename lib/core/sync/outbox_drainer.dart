import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../database/app_database.dart';
import '../database/sync_outbox_writer.dart';

/// Sends one row to one table. The only part of draining that touches a
/// network, kept to one function so everything else here is testable offline.
/// Sends one row to one table.
///
/// [insertOnly] asks for INSERT ... ON CONFLICT DO NOTHING rather than an
/// upsert. That is not an optimisation: an upsert on an existing row becomes
/// an UPDATE, and the sightings table deliberately has no UPDATE policy, so
/// every sighting retry was rejected by row-level security with
/// "new row violates row-level security policy (USING expression)". The
/// immutability guarantee and the drain contradicted each other until this
/// existed, and only the real server ever said so.
typedef PushRow = Future<void> Function(
  String table,
  Map<String, Object?> row, {
  required bool insertOnly,
});

/// Uploads one file's bytes to one storage path.
///
/// Separate from [PushRow] because a photo is not a row: it has no table, it
/// can fail for reasons a row cannot (the file is gone), and it is the one
/// thing in the queue whose payload is a pointer rather than the data itself.
typedef PushPhoto = Future<void> Function({
  required String localPath,
  required String storagePath,
});

/// Entities that are written once and never changed.
///
/// A sighting is a moment that happened. §32 builds aggregate health out of
/// these, and a record that can be rewritten afterwards is not evidence of
/// anything — which is why the table has no UPDATE policy, and why these have
/// to be pushed as inserts.
const _immutable = {'sighting'};

/// Which Postgres table each outbox entity lands in.
const _tables = {
  'animal': 'animals',
  'sighting': 'sightings',
  'user': 'users',
  'friendship': 'friendships',
  'user_badge': 'user_badges',
};

/// What one drain did.
@immutable
class DrainResult {
  final int sent;
  final int failed;

  /// True when the drain stopped early because the network is clearly gone.
  ///
  /// Distinguished from per-row failure so the UI can say "offline" rather
  /// than "12 discoveries failed to sync", which is alarming and wrong.
  final bool offline;

  const DrainResult({this.sent = 0, this.failed = 0, this.offline = false});

  bool get idle => sent == 0 && failed == 0;
}

/// Empties the outbox, oldest first.
///
/// Every send is an **upsert keyed by the row's own id**, so a retry after an
/// ambiguous failure — the write landed but the response was lost, which is
/// the ordinary shape of a flaky connection — cannot create a duplicate.
class OutboxDrainer {
  final SyncOutboxWriter outbox;
  final PushRow push;

  /// Null in tests that only care about rows. A photo row then fails rather
  /// than silently succeeding, which is the honest default: a drainer with no
  /// way to upload has not uploaded anything.
  final PushPhoto? pushPhoto;

  /// How many failures a row may collect before it stops being retried on
  /// every single drain.
  ///
  /// It is never deleted. A row past this limit is still in the queue and
  /// still visible; it is simply no longer tried on every sync, because a
  /// permanently rejected row would otherwise block the queue behind it
  /// forever — and the queue is ordered, so one poisoned row means nothing
  /// after it ever syncs.
  static const maxAttempts = 5;

  const OutboxDrainer({
    required this.outbox,
    required this.push,
    this.pushPhoto,
  });

  Future<DrainResult> drain() async {
    final pending = await outbox.pending();
    if (pending.isEmpty) return const DrainResult();

    var sent = 0;
    var failed = 0;

    for (final row in pending) {
      if (row.attempts >= maxAttempts) continue;

      if (row.entity == 'photo') {
        if (await _sendPhoto(row)) {
          sent++;
        } else {
          failed++;
        }
        continue;
      }

      final table = _tables[row.entity];
      if (table == null) {
        // An entity this build does not know about, which means a downgrade
        // or a corrupted row. Counted as failed rather than dropped: deleting
        // data because we cannot read it is how a sync bug becomes a data
        // loss bug.
        await outbox.markFailed(row.id, 'unknown entity: ${row.entity}');
        failed++;
        continue;
      }

      try {
        await push(
          table,
          jsonDecode(row.payload) as Map<String, Object?>,
          insertOnly: _immutable.contains(row.entity),
        );
        await outbox.markSent(row.id);
        sent++;
      } on Object catch (e) {
        await outbox.markFailed(row.id, e.toString());
        failed++;

        // Stop the whole drain on what looks like a dead network rather than
        // marching through fifty rows to fail fifty times. Each of those
        // failures costs an attempt, and five drains offline would exhaust
        // every row's budget without a single real rejection.
        if (_looksOffline(e)) {
          return DrainResult(sent: sent, failed: failed, offline: true);
        }
      }
    }

    return DrainResult(sent: sent, failed: failed);
  }

  /// Uploads one photo. Returns whether it left the queue.
  Future<bool> _sendPhoto(SyncOutboxData row) async {
    final upload = pushPhoto;
    if (upload == null) {
      await outbox.markFailed(row.id, 'no photo transport');
      return false;
    }

    final payload = jsonDecode(row.payload) as Map<String, Object?>;
    try {
      await upload(
        localPath: payload['local_path']! as String,
        storagePath: payload['storage_path']! as String,
      );
      await outbox.markSent(row.id);
      return true;
    } on Object catch (e) {
      // A missing file is permanent, not transient, so it is allowed to burn
      // its attempts and stop. The discovery itself is already on the server;
      // what is lost is the picture, and retrying forever will not bring a
      // deleted file back.
      await outbox.markFailed(row.id, e.toString());
      return false;
    }
  }

  /// Whether this failure is the network rather than the request.
  ///
  /// Deliberately crude, and deliberately biased toward "offline": treating a
  /// real rejection as offline costs one delayed retry, while treating an
  /// outage as a rejection burns the attempt budget on every queued row.
  static bool _looksOffline(Object error) {
    final s = error.toString().toLowerCase();
    return s.contains('socket') ||
        s.contains('failed host lookup') ||
        s.contains('network') ||
        s.contains('connection') ||
        s.contains('timed out') ||
        error is TimeoutException;
  }
}
