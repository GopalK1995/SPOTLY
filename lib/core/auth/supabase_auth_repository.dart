import 'package:supabase_flutter/supabase_flutter.dart';

import '../../shared/models/spotly_user.dart';
import '../../shared/repositories/auth_repository.dart';

/// Supabase project configuration, supplied at build time so no credentials
/// live in the repo:
///
///   flutter run --dart-define-from-file=env.json
///
/// `env.json` sits at the repo root and is gitignored. The publishable key
/// (`sb_publishable_...`) is designed to ship inside the client and is
/// constrained by row-level security. The legacy `anonKey` parameter it
/// replaces is deprecated in supabase_flutter.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
);

/// Redirect target registered in three places, which must all match exactly:
/// the Android manifest's intent-filter, this constant, and Supabase ->
/// Authentication -> URL Configuration -> Redirect URLs.
const supabaseRedirect = 'io.spotly.app://login-callback';

/// [AuthRepository] backed by Supabase Auth with Google as the only provider.
///
/// The only file in the app allowed to import `supabase_flutter`, besides
/// `main.dart`'s one-line initialisation call.
class SupabaseAuthRepository implements AuthRepository {
  final SupabaseClient _client;
  const SupabaseAuthRepository(this._client);

  @override
  SpotlyUser? get currentUser => _map(_client.auth.currentUser);

  @override
  Stream<SpotlyUser?> authStateChanges() =>
      _client.auth.onAuthStateChange.map((event) => _map(event.session?.user));

  @override
  Future<SpotlyUser> signInWithGoogle() async {
    // Subscribe *before* launching the browser. Starting the listener
    // afterwards can miss a session that arrives while we are still setting
    // up — a race that shows up only on fast devices.
    final session = _client.auth.onAuthStateChange
        .map((e) => e.session)
        .firstWhere((s) => s != null)
        .timeout(const Duration(minutes: 3));

    // Returns as soon as the browser opens; the session arrives later via
    // the io.spotly.app://login-callback deep link.
    await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: supabaseRedirect,
    );

    final user = _map((await session)!.user);
    if (user == null) {
      throw StateError('Signed in but Supabase returned no user');
    }
    return user;
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  /// Google supplies the display name as `full_name` or `name` depending on
  /// the account type; falling back to the email local-part keeps the
  /// profile screen from opening with an empty field.
  static SpotlyUser? _map(User? u) {
    if (u == null) return null;
    final meta = u.userMetadata ?? const <String, dynamic>{};
    final name = (meta['full_name'] ?? meta['name']) as String?;
    return SpotlyUser(
      id: u.id,
      displayName: name != null && name.trim().isNotEmpty
          ? name.trim()
          : (u.email?.split('@').first ?? 'Explorer'),
      photoUrl: (meta['avatar_url'] ?? meta['picture']) as String?,
      createdAt: DateTime.tryParse(u.createdAt) ?? DateTime.now(),
    );
  }
}
