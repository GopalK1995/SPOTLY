import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/notifications/local_notification_service.dart';

void main() {
  // Android identifies a notification by an int, and re-posting the same int
  // REPLACES the notification already on screen. That is the whole mechanism
  // by which unlocking a badge twice does not leave two copies, so the mapping
  // from our String ids onto that int has to be stable and collision-light.
  test('the same id always maps to the same int', () {
    expect(
      stableNotificationId('badge:b-first-spot'),
      stableNotificationId('badge:b-first-spot'),
    );
  });

  test('the value is pinned, not merely self-consistent', () {
    // A pinned value is what makes this a cross-run guarantee rather than a
    // within-run one. `String.hashCode` would satisfy the test above and still
    // be free to change between releases, which would resurrect the duplicate
    // notification this exists to prevent.
    expect(stableNotificationId('badge:b-first-spot'), 796900062);
    expect(stableNotificationId('nearby:a12'), 2143778508);
  });

  test('different subjects do not collide', () {
    final ids = [
      for (final b in [
        'b-first-spot',
        'b-collector',
        'b-bird-watcher',
        'b-rare-find',
        'b-explorer',
        'b-community-helper',
        'b-friend-finder',
      ])
        stableNotificationId('badge:$b'),
      for (var i = 1; i <= 30; i++) stableNotificationId('nearby:a$i'),
    ];
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('every id is a positive 31-bit int', () {
    // Android takes a signed 32-bit int. Negative is legal but reads as a bug
    // in logcat, and overflow past 32 bits is not.
    for (final s in ['badge:x', 'nearby:a1', '', 'a' * 500]) {
      final id = stableNotificationId(s);
      expect(id, greaterThanOrEqualTo(0));
      expect(id, lessThanOrEqualTo(0x7FFFFFFF));
    }
  });
}
