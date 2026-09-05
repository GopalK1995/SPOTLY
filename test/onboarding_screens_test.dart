import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/auth/screens/camera_screen.dart';
import 'package:spotly/features/auth/screens/location_screen.dart';
import 'package:spotly/features/auth/screens/profile_setup_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/spotly_user.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_location_service.dart';
import 'fakes/fake_onboarding_state.dart';

final _alice = SpotlyUser(
  id: 'sb-uuid-1',
  displayName: 'Alice',
  createdAt: DateTime(2026, 8, 24),
);

Widget _wrap(
  Widget child, {
  required bool locationGranted,
  FakeOnboardingState? flag,
}) {
  // A real (if tiny) router. These screens navigate with `context.go`,
  // which throws under a plain MaterialApp — so a harness without a router
  // would make every tap test fail for the wrong reason.
  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      GoRoute(path: '/start', builder: (_, _) => child),
      GoRoute(
        path: '/onboarding/camera',
        builder: (_, _) => const CameraScreen(),
      ),
      GoRoute(
        path: '/onboarding/profile',
        builder: (_, _) => const ProfileSetupScreen(),
      ),
      GoRoute(path: '/explore', builder: (_, _) => const Text('explore')),
    ],
  );

  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(initialUser: _alice),
      ),
      onboardingStateRepositoryProvider.overrideWithValue(
        flag ?? FakeOnboardingState(),
      ),
      initialOnboardingCompleteProvider.overrideWithValue(false),
      locationServiceProvider.overrideWithValue(
        FakeLocationService(
          granted: locationGranted,
          position: const GeoPoint(lat: 12.9716, lng: 77.5946),
        ),
      ),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('granting location advances to the camera step', (tester) async {
    await tester.pumpWidget(
      _wrap(const LocationScreen(), locationGranted: true),
    );

    await tester.tap(find.text('Enable location'));
    await tester.pumpAndSettle();

    expect(find.text('Your camera is the field notebook'), findsOneWidget);
  });

  testWidgets('denying location explains rather than dead-ends', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const LocationScreen(), locationGranted: false),
    );

    await tester.tap(find.text('Enable location'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Settings'), findsOneWidget);
  });

  testWidgets('camera screen requests nothing and can be skipped', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const CameraScreen(), locationGranted: true));

    expect(find.text('Maybe later'), findsOneWidget);
    expect(find.text('Sounds good'), findsOneWidget);
  });

  testWidgets('profile pre-fills the name from the signed-in user', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const ProfileSetupScreen(), locationGranted: true),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'Alice'), findsOneWidget);
  });

  testWidgets('finishing the profile persists the onboarding flag', (
    tester,
  ) async {
    final flag = FakeOnboardingState();
    await tester.pumpWidget(
      _wrap(const ProfileSetupScreen(), locationGranted: true, flag: flag),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start spotting'));
    await tester.pumpAndSettle();

    expect(await flag.isComplete(), isTrue);
  });

  testWidgets('an empty name cannot finish onboarding', (tester) async {
    final flag = FakeOnboardingState();
    await tester.pumpWidget(
      _wrap(const ProfileSetupScreen(), locationGranted: true, flag: flag),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Start spotting'));
    await tester.pumpAndSettle();

    expect(await flag.isComplete(), isFalse);
    expect(find.textContaining('name'), findsWidgets);
  });
}
