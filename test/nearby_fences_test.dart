import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/notifications/nearby_fences.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/notification_prefs.dart';

import 'fakes/fake_geofence_service.dart';
import 'fakes/fake_notification_prefs.dart';

const _centre = GeoPoint(lat: 12.9716, lng: 77.5946);

SpotlyUser _user(String id, String name) =>
    SpotlyUser(id: id, displayName: name, createdAt: DateTime(2026, 8, 1));

Friend _friend(String id, String name) =>
    Friend(id: 'f-$id', user: _user(id, name), since: DateTime(2026, 9, 1));

Animal _animal(String id, String owner, {double dLat = 0.001}) => Animal(
  id: id,
  name: id,
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: GeoPoint(lat: _centre.lat + dLat, lng: _centre.lng),
  sightingCount: 0,
  lastSeenAt: DateTime(2026, 9, 1),
  createdBy: owner,
);

void main() {
  test('no friends means no fences', () {
    // The feature is invisible until you add someone, which is honest: a
    // nudge about a stranger's animal is not what §21 describes.
    final fences = fencesFor(
      friends: const [],
      animals: [_animal('a1', 'seed-u-arun')],
      confirmedAnimalIds: const {},
      centre: _centre,
    );
    expect(fences, isEmpty);
  });

  test('only friends animals are fenced', () {
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [
        _animal('a-friend', 'seed-u-arun'),
        _animal('a-stranger', 'seed-u-priya'),
        _animal('a-mine', 'u-me'),
      ],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.map((f) => f.id), ['a-friend']);
  });

  test('an animal I have already confirmed is not fenced', () {
    // The nudge is "go and see this one". Once seen, it is noise.
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [_animal('a1', 'seed-u-arun'), _animal('a2', 'seed-u-arun')],
      confirmedAnimalIds: const {'a1'},
      centre: _centre,
    );

    expect(fences.map((f) => f.id), ['a2']);
  });

  test('fences are capped well under the platform limit', () {
    // Android allows 100 per app, and each costs battery.
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [
        for (var i = 0; i < 80; i++)
          _animal('a$i', 'seed-u-arun', dLat: 0.0001 * i),
      ],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.length, lessThanOrEqualTo(maxFences));
    expect(maxFences, lessThan(100));
  });

  test('the nearest are kept when there are too many', () {
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [
        for (var i = 0; i < 80; i++)
          _animal('a$i', 'seed-u-arun', dLat: 0.0001 * (80 - i)),
      ],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    // a79 is closest by construction, so it must survive the cap.
    expect(fences.map((f) => f.id), contains('a79'));
  });

  test('a fence radius is wider than the fuzzing', () {
    // Positions are moved ~150m for privacy. A radius tighter than that would
    // fire in the wrong place, or never fire at all.
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [_animal('a1', 'seed-u-arun')],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.single.radiusMetres, greaterThan(150));
  });

  test('an animal with no owner is not fenced', () {
    // createdBy is nullable on the model; a null must not match a friend.
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [
        Animal(
          id: 'a-orphan',
          name: 'Orphan',
          speciesId: 's1',
          photoUrl: 'assets/mock/dog.jpg',
          approxLocation: _centre,
          sightingCount: 0,
          lastSeenAt: DateTime(2026, 9, 1),
        ),
      ],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences, isEmpty);
  });

  test('nothing is registered while the switch is off', () async {
    // Definition of done item 10.
    final fences = FakeGeofenceService();
    final prefs = FakeNotificationPrefs()
      ..values[NotificationChannel.nearby] = false;

    await NearbyFenceController(geofences: fences, prefs: prefs).refresh(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [_animal('a1', 'seed-u-arun')],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.registered, isEmpty);
    expect(fences.cleared, isTrue);
  });

  test('nothing is registered when permission was revoked', () async {
    // The switch can stay on while the user turns the permission off in
    // system settings. Monitoring anyway would be a breach.
    final fences = FakeGeofenceService(granted: false);
    final prefs = FakeNotificationPrefs()
      ..values[NotificationChannel.nearby] = true;

    await NearbyFenceController(geofences: fences, prefs: prefs).refresh(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [_animal('a1', 'seed-u-arun')],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.registered, isEmpty);
  });

  test(
    'with the switch on and permission granted, fences are registered',
    () async {
      final fences = FakeGeofenceService();
      final prefs = FakeNotificationPrefs()
        ..values[NotificationChannel.nearby] = true;

      await NearbyFenceController(geofences: fences, prefs: prefs).refresh(
        friends: [_friend('seed-u-arun', 'Arun')],
        animals: [_animal('a1', 'seed-u-arun')],
        confirmedAnimalIds: const {},
        centre: _centre,
      );

      expect(fences.registered.map((f) => f.id), ['a1']);
    },
  );
}
