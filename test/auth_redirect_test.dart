import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/navigation/app_router.dart';

void main() {
  group('signed out', () {
    test('is sent to welcome from anywhere else', () {
      expect(
        authRedirect(
          signedIn: false,
          onboardingDone: false,
          location: '/explore',
        ),
        '/welcome',
      );
      expect(
        authRedirect(
          signedIn: false,
          onboardingDone: false,
          location: '/splash',
        ),
        '/welcome',
      );
      expect(
        authRedirect(
          signedIn: false,
          onboardingDone: true,
          location: '/profile',
        ),
        '/welcome',
      );
    });

    test('is left alone on the pre-auth screens', () {
      expect(
        authRedirect(
          signedIn: false,
          onboardingDone: false,
          location: '/welcome',
        ),
        isNull,
      );
      expect(
        authRedirect(
          signedIn: false,
          onboardingDone: false,
          location: '/signin',
        ),
        isNull,
      );
    });
  });

  group('signed in, onboarding incomplete', () {
    test('is pulled into the onboarding flow', () {
      expect(
        authRedirect(
          signedIn: true,
          onboardingDone: false,
          location: '/explore',
        ),
        '/onboarding/location',
      );
      expect(
        authRedirect(
          signedIn: true,
          onboardingDone: false,
          location: '/signin',
        ),
        '/onboarding/location',
      );
    });

    test('may move freely within onboarding', () {
      expect(
        authRedirect(
          signedIn: true,
          onboardingDone: false,
          location: '/onboarding/location',
        ),
        isNull,
      );
      expect(
        authRedirect(
          signedIn: true,
          onboardingDone: false,
          location: '/onboarding/camera',
        ),
        isNull,
      );
      expect(
        authRedirect(
          signedIn: true,
          onboardingDone: false,
          location: '/onboarding/profile',
        ),
        isNull,
      );
    });
  });

  group('signed in, onboarding complete', () {
    test('cannot go back into onboarding or the sign-in wall', () {
      expect(
        authRedirect(
          signedIn: true,
          onboardingDone: true,
          location: '/welcome',
        ),
        '/explore',
      );
      expect(
        authRedirect(signedIn: true, onboardingDone: true, location: '/signin'),
        '/explore',
      );
      expect(
        authRedirect(
          signedIn: true,
          onboardingDone: true,
          location: '/onboarding/camera',
        ),
        '/explore',
      );
      expect(
        authRedirect(signedIn: true, onboardingDone: true, location: '/splash'),
        '/explore',
      );
    });

    test('is left alone in the app proper', () {
      expect(
        authRedirect(
          signedIn: true,
          onboardingDone: true,
          location: '/explore',
        ),
        isNull,
      );
      expect(
        authRedirect(
          signedIn: true,
          onboardingDone: true,
          location: '/friends',
        ),
        isNull,
      );
      expect(
        authRedirect(
          signedIn: true,
          onboardingDone: true,
          location: '/profile',
        ),
        isNull,
      );
    });
  });
}
