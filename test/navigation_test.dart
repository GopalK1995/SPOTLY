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

void main() {
  testWidgets('shell shows four tabs and opens on Explore', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // The app shell hosts the badge celebration (Phase 9), which reads
          // the milestone watcher, and that needs both notification providers.
          notificationServiceProvider.overrideWithValue(
            FakeNotificationService(),
          ),
          notificationPrefsProvider.overrideWithValue(FakeNotificationPrefs()),
          animalRepositoryProvider.overrideWithValue(FakeAnimalRepository()),
          locationServiceProvider.overrideWithValue(
            FakeLocationService(granted: false),
          ),
          tileProviderProvider.overrideWithValue(
            const OpenFreeMapTileProvider(),
          ),
          // Signed in and past onboarding, so the router's redirect lands on
          // the shell. Without these the auth provider slots throw.
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(
              initialUser: SpotlyUser(
                id: 'u-test',
                displayName: 'Tester',
                createdAt: DateTime(2026, 8, 24),
              ),
            ),
          ),
          signInHandoverProvider.overrideWithValue(FakeSignInHandover()),
          onboardingStateRepositoryProvider.overrideWithValue(
            FakeOnboardingState(complete: true),
          ),
          initialOnboardingCompleteProvider.overrideWithValue(true),
        ],
        child: const SpotlyApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Explore'), findsWidgets);
    expect(find.text('Discoveries'), findsWidgets);
    expect(find.text('Friends'), findsWidgets);
    expect(find.text('Profile'), findsWidgets);
  });
}
