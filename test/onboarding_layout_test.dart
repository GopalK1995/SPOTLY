import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/auth/screens/camera_screen.dart';
import 'package:spotly/features/auth/screens/location_screen.dart';
import 'package:spotly/features/auth/screens/profile_setup_screen.dart';
import 'package:spotly/features/auth/screens/sign_in_screen.dart';
import 'package:spotly/features/auth/screens/welcome_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/spotly_user.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_location_service.dart';
import 'fakes/fake_onboarding_state.dart';
import 'fakes/fake_sign_in_handover.dart';

/// Regression tests for a bug found on a real emulator, not in CI: on a
/// 360x640dp screen the camera step overflowed by 19px and the profile step
/// by 79px, pushing the name field and its button off-screen entirely.
///
/// The default `flutter_test` surface is 800x600 logical, which is *wider*
/// and shorter in a way that never triggered it — the text wrapped to fewer
/// lines, so the column fitted. Height alone was not the problem; height
/// combined with a narrow width that forces more line wraps was.
final _alice = SpotlyUser(
  id: 'sb-uuid-1',
  displayName: 'Gopala Krishnan R',
  createdAt: DateTime(2026, 8, 24),
);

Widget _wrap(Widget child) {
  final router = GoRouter(
    initialLocation: '/start',
    routes: [GoRoute(path: '/start', builder: (_, _) => child)],
  );
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(initialUser: _alice),
      ),
      signInHandoverProvider.overrideWithValue(FakeSignInHandover()),
      onboardingStateRepositoryProvider.overrideWithValue(
        FakeOnboardingState(),
      ),
      initialOnboardingCompleteProvider.overrideWithValue(false),
      locationServiceProvider.overrideWithValue(
        FakeLocationService(
          granted: true,
          position: const GeoPoint(lat: 12.9716, lng: 77.5946),
        ),
      ),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

/// The emulator this was reproduced on: 540x960 at density 240.
void _useSmallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(540, 960);
  tester.view.devicePixelRatio = 1.5;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  final screens = <String, Widget>{
    'welcome': const WelcomeScreen(),
    'sign in': const SignInScreen(),
    'location': const LocationScreen(),
    'camera': const CameraScreen(),
    'profile': const ProfileSetupScreen(),
  };

  screens.forEach((name, screen) {
    testWidgets('$name step does not overflow on a 360x640dp screen', (
      tester,
    ) async {
      _useSmallPhone(tester);
      await tester.pumpWidget(_wrap(screen));
      await tester.pumpAndSettle();

      expect(
        tester.takeException(),
        isNull,
        reason: '$name overflowed its viewport',
      );
    });
  });

  testWidgets('profile keeps its name field and button reachable', (
    tester,
  ) async {
    _useSmallPhone(tester);
    await tester.pumpWidget(_wrap(const ProfileSetupScreen()));
    await tester.pumpAndSettle();

    // Both must exist; if the column overflows they are clipped away and
    // onboarding cannot be completed at all.
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Start spotting'), findsOneWidget);

    await tester.ensureVisible(find.text('Start spotting'));
    await tester.tap(find.text('Start spotting'));
    await tester.pumpAndSettle();
  });
}
