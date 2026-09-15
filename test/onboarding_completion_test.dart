import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/notifications/notification_providers.dart';
import 'package:spotly/core/maps/openfreemap_tile_provider.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/main.dart';
import 'package:spotly/shared/models/spotly_user.dart';

import 'fakes/fake_notification_prefs.dart';
import 'fakes/fake_notification_service.dart';
import 'fakes/fake_animal_repository.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_location_service.dart';
import 'fakes/fake_onboarding_state.dart';
import 'fakes/fake_sign_in_handover.dart';

/// Regression test for a bug found on a real device: finishing the profile
/// step marked onboarding complete but the app stayed on that screen.
///
/// `markDone()` flips `onboardingCompleteProvider`, but the router's
/// `refreshListenable` only watched the auth stream, so nothing told it to
/// re-evaluate its redirect. Every unit test passed — the flag really was
/// persisted — while the app was visibly stuck.
final _alice = SpotlyUser(
  id: 'sb-uuid-1',
  displayName: 'Gopala Krishnan R',
  createdAt: DateTime(2026, 8, 24),
);

Widget _app(FakeOnboardingState flag) => ProviderScope(
  overrides: [
    // The app shell hosts the badge celebration (Phase 9), which reads
    // the milestone watcher, and that needs both notification providers.
    notificationServiceProvider.overrideWithValue(FakeNotificationService()),
    notificationPrefsProvider.overrideWithValue(FakeNotificationPrefs()),
    animalRepositoryProvider.overrideWithValue(FakeAnimalRepository()),
    locationServiceProvider.overrideWithValue(
      FakeLocationService(granted: true),
    ),
    tileProviderProvider.overrideWithValue(const OpenFreeMapTileProvider()),
    authRepositoryProvider.overrideWithValue(
      FakeAuthRepository(initialUser: _alice),
    ),
    signInHandoverProvider.overrideWithValue(FakeSignInHandover()),
    onboardingStateRepositoryProvider.overrideWithValue(flag),
    initialOnboardingCompleteProvider.overrideWithValue(false),
  ],
  child: const SpotlyApp(),
);

void main() {
  testWidgets(
    'a signed-in user with onboarding incomplete starts at location',
    (tester) async {
      await tester.pumpWidget(_app(FakeOnboardingState()));
      await tester.pumpAndSettle();

      expect(find.text('Enable location'), findsOneWidget);
    },
  );

  testWidgets('completing the profile step lands on the app shell', (
    tester,
  ) async {
    final flag = FakeOnboardingState();
    await tester.pumpWidget(_app(flag));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Enable location'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sounds good'));
    await tester.pumpAndSettle();

    expect(find.text('Start spotting'), findsOneWidget);
    await tester.tap(find.text('Start spotting'));
    await tester.pumpAndSettle();

    // The flag is persisted...
    expect(await flag.isComplete(), isTrue);
    // ...and, the part that was broken, the router actually moves on.
    expect(
      find.byType(NavigationBar),
      findsOneWidget,
      reason: 'onboarding completed but the router never redirected',
    );
  });
}
