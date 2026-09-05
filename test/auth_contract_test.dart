import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/spotly_user.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_onboarding_state.dart';

final _alice = SpotlyUser(
  id: 'sb-uuid-1',
  displayName: 'Alice',
  photoUrl: 'https://example.com/a.jpg',
  createdAt: DateTime(2026, 8, 24),
);

void main() {
  test('starts signed out when given no initial user', () {
    final auth = FakeAuthRepository();
    expect(auth.currentUser, isNull);
  });

  test('starts signed in when given an initial user', () {
    final auth = FakeAuthRepository(initialUser: _alice);
    expect(auth.currentUser, _alice);
  });

  test('signInWithGoogle returns the user and updates currentUser', () async {
    final auth = FakeAuthRepository(signInResult: _alice);
    final result = await auth.signInWithGoogle();
    expect(result, _alice);
    expect(auth.currentUser, _alice);
  });

  test(
    'authStateChanges emits the user on sign in and null on sign out',
    () async {
      final auth = FakeAuthRepository(signInResult: _alice);
      final emitted = <SpotlyUser?>[];
      final sub = auth.authStateChanges().listen(emitted.add);

      await auth.signInWithGoogle();
      await auth.signOut();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(emitted, [_alice, null]);
    },
  );

  test('signOut clears currentUser', () async {
    final auth = FakeAuthRepository(initialUser: _alice);
    await auth.signOut();
    expect(auth.currentUser, isNull);
    expect(auth.signOutCalled, isTrue);
  });

  test('SpotlyUser equality is by value, not identity', () {
    final a = SpotlyUser(id: 'x', displayName: 'A', createdAt: DateTime(2026));
    final b = SpotlyUser(id: 'x', displayName: 'A', createdAt: DateTime(2026));
    expect(a, b);
    expect(a.hashCode, b.hashCode);
  });

  test('onboarding flag starts false and latches true', () async {
    final flag = FakeOnboardingState();
    expect(await flag.isComplete(), isFalse);
    await flag.markComplete();
    expect(await flag.isComplete(), isTrue);
  });
}
