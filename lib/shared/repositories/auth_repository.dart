import '../models/spotly_user.dart';

/// How the app authenticates. Pure Dart, zero package imports.
///
/// Implemented by `SupabaseAuthRepository` in `lib/core/auth/` and by
/// `FakeAuthRepository` in tests. Adding Apple Sign-In later means adding
/// one method here, not restructuring anything.
abstract interface class AuthRepository {
  /// The signed-in user, or null. Reads synchronously from a restored session.
  SpotlyUser? get currentUser;

  /// Emits on every sign-in and sign-out. Drives the router redirect.
  Stream<SpotlyUser?> authStateChanges();

  Future<SpotlyUser> signInWithGoogle();

  Future<void> signOut();
}
