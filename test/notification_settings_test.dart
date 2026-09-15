import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/features/friends/friend_providers.dart';
import 'package:spotly/features/notifications/notification_providers.dart';
import 'package:spotly/features/notifications/notification_settings_screen.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/notification_prefs.dart';

import 'fakes/fake_animal_repository.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_friend_repository.dart';
import 'fakes/fake_geofence_service.dart';
import 'fakes/fake_location_service.dart';
import 'fakes/fake_notification_prefs.dart';
import 'fakes/fake_notification_service.dart';

late FakeNotificationPrefs prefs;
late FakeGeofenceService fences;
late FakeNotificationService notifications;

const _centre = GeoPoint(lat: 12.9716, lng: 77.5946);

final _me = SpotlyUser(
  id: 'u-me',
  displayName: 'Krishna',
  createdAt: DateTime(2026, 8, 1),
);

final _arun = SpotlyUser(
  id: 'seed-u-arun',
  displayName: 'Arun',
  createdAt: DateTime(2026, 8, 1),
);

/// One of Arun's animals, close enough to be worth a fence.
final _kiwi = Animal(
  id: 'a1',
  name: 'Kiwi',
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: const GeoPoint(lat: 12.9726, lng: 77.5946),
  sightingCount: 1,
  lastSeenAt: DateTime(2026, 9, 1),
  createdBy: 'seed-u-arun',
);

/// Turning the switch on has to reach the operating system, and the set of
/// fences is derived from friends, nearby animals, your own sightings and
/// where you are. So the whole chain is wired here rather than stubbed at the
/// controller: a settings test that could not see a fence appear was exactly
/// how the missing call went unnoticed.
Widget _screen({
  bool locationGranted = true,
  bool notifyGranted = true,
  List<Friend> friends = const [],
}) {
  prefs = FakeNotificationPrefs();
  fences = FakeGeofenceService(granted: locationGranted);
  notifications = FakeNotificationService(granted: notifyGranted);

  return ProviderScope(
    overrides: [
      notificationPrefsProvider.overrideWithValue(prefs),
      geofenceServiceProvider.overrideWithValue(fences),
      notificationServiceProvider.overrideWithValue(notifications),
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(initialUser: _me),
      ),
      animalRepositoryProvider.overrideWithValue(
        FakeAnimalRepository(animals: [_kiwi]),
      ),
      friendRepositoryProvider.overrideWithValue(
        FakeFriendRepository(friends: friends),
      ),
      locationServiceProvider.overrideWithValue(
        FakeLocationService(granted: true, position: _centre),
      ),
    ],
    child: const MaterialApp(home: NotificationSettingsScreen()),
  );
}

Friend _friendship(SpotlyUser user) =>
    Friend(id: 'f-${user.id}', user: user, since: DateTime(2026, 9, 1));

Future<void> _toggle(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(SwitchListTile, label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('four switches, two of them disabled with a reason', (
    tester,
  ) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    expect(find.byType(SwitchListTile), findsNWidgets(4));
    expect(find.textContaining('with sync'), findsNWidgets(2));

    final disabled = tester
        .widgetList<SwitchListTile>(find.byType(SwitchListTile))
        .where((s) => s.onChanged == null);
    expect(disabled, hasLength(2));
  });

  testWidgets('turning nearby on asks for background location', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await _toggle(tester, 'Nearby animals');

    expect(fences.permissionRequested, isTrue);
    expect(await prefs.isEnabled(NotificationChannel.nearby), isTrue);
  });

  testWidgets('turning nearby on actually registers a fence', (tester) async {
    // The preference alone monitors nothing. This is the assertion that fails
    // if the settings screen sets the switch and never asks the operating
    // system to watch anything -- which is how it was first written.
    await tester.pumpWidget(_screen(friends: [_friendship(_arun)]));
    await tester.pumpAndSettle();

    await _toggle(tester, 'Nearby animals');

    expect(fences.registered.map((f) => f.id), ['a1']);
  });

  testWidgets('a refused switch registers nothing, friends or not', (
    tester,
  ) async {
    // Same inputs as the test above, so the only difference is the refusal.
    await tester.pumpWidget(
      _screen(locationGranted: false, friends: [_friendship(_arun)]),
    );
    await tester.pumpAndSettle();

    await _toggle(tester, 'Nearby animals');

    expect(fences.registered, isEmpty);
  });

  testWidgets('refusing permission returns the switch to off', (tester) async {
    // A switch that reads "on" while silently failing is worse than one that
    // reads "off".
    await tester.pumpWidget(_screen(locationGranted: false));
    await tester.pumpAndSettle();

    await _toggle(tester, 'Nearby animals');

    expect(await prefs.isEnabled(NotificationChannel.nearby), isFalse);
    expect(find.textContaining('needs location'), findsOneWidget);
    expect(fences.registered, isEmpty);
  });

  testWidgets('turning nearby off clears every fence', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await _toggle(tester, 'Nearby animals');
    await _toggle(tester, 'Nearby animals');

    expect(await prefs.isEnabled(NotificationChannel.nearby), isFalse);
    expect(fences.cleared, isTrue);
  });

  testWidgets('the milestone switch needs no location permission', (
    tester,
  ) async {
    // It costs nothing, so asking would be exactly the over-permissioning
    // §22 warns about.
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await _toggle(tester, 'Badge milestones');

    expect(fences.permissionRequested, isFalse);
  });

  testWidgets('a disabled switch cannot be turned on', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await _toggle(tester, 'Friend discoveries');

    expect(
      await prefs.isEnabled(NotificationChannel.friendDiscovery),
      isFalse,
      reason: 'it has nothing to fire on until sync exists',
    );
  });
}
