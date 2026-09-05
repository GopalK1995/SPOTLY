import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/auth/screens/sign_in_screen.dart';
import 'package:spotly/features/auth/screens/welcome_screen.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/sign_in_handover.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_onboarding_state.dart';

final _alice = SpotlyUser(
  id: 'sb-uuid-1',
  displayName: 'Alice',
  createdAt: DateTime(2026, 8, 24),
);

class RecordingHandover implements SignInHandover {
  final calls = <SpotlyUser>[];
  @override
  Future<void> run(SpotlyUser user) async => calls.add(user);
}

Widget _wrap(Widget child,
    {required FakeAuthRepository auth, SignInHandover? handover}) {
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      signInHandoverProvider.overrideWithValue(handover ?? RecordingHandover()),
      onboardingStateRepositoryProvider.overrideWithValue(FakeOnboardingState()),
      initialOnboardingCompleteProvider.overrideWithValue(false),
    ],
    child: MaterialApp(home: child),
  );
}

void main() {
  testWidgets('welcome screen shows the product promise and a CTA',
      (tester) async {
    await tester
        .pumpWidget(_wrap(const WelcomeScreen(), auth: FakeAuthRepository()));
    expect(find.text('Start Exploring'), findsOneWidget);
  });

  testWidgets('sign-in screen offers exactly one provider', (tester) async {
    await tester
        .pumpWidget(_wrap(const SignInScreen(), auth: FakeAuthRepository()));
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.textContaining('Apple'), findsNothing);
    expect(find.textContaining('Email'), findsNothing);
  });

  testWidgets('tapping sign in authenticates then runs the handover',
      (tester) async {
    final auth = FakeAuthRepository(signInResult: _alice);
    final handover = RecordingHandover();
    await tester
        .pumpWidget(_wrap(const SignInScreen(), auth: auth, handover: handover));

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(auth.currentUser, _alice);
    expect(handover.calls, [_alice]);
  });

  testWidgets('a failed sign-in shows an error and does not run the handover',
      (tester) async {
    // No signInResult, so the fake throws.
    final auth = FakeAuthRepository();
    final handover = RecordingHandover();
    await tester
        .pumpWidget(_wrap(const SignInScreen(), auth: auth, handover: handover));

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(handover.calls, isEmpty);
    expect(find.textContaining('could not sign you in'), findsOneWidget);
  });
}
