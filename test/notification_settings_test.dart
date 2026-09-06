import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/notifications/notification_providers.dart';
import 'package:spotly/features/notifications/notification_settings_screen.dart';
import 'package:spotly/shared/repositories/notification_prefs.dart';

import 'fakes/fake_geofence_service.dart';
import 'fakes/fake_notification_prefs.dart';
import 'fakes/fake_notification_service.dart';

late FakeNotificationPrefs prefs;
late FakeGeofenceService fences;
late FakeNotificationService notifications;

Widget _screen({bool locationGranted = true, bool notifyGranted = true}) {
  prefs = FakeNotificationPrefs();
  fences = FakeGeofenceService(granted: locationGranted);
  notifications = FakeNotificationService(granted: notifyGranted);
  return ProviderScope(
    overrides: [
      notificationPrefsProvider.overrideWithValue(prefs),
      geofenceServiceProvider.overrideWithValue(fences),
      notificationServiceProvider.overrideWithValue(notifications),
    ],
    child: const MaterialApp(home: NotificationSettingsScreen()),
  );
}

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
