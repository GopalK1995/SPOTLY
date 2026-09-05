import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/repositories/auth_repository.dart';
import '../../shared/repositories/onboarding_state_repository.dart';
import '../../shared/repositories/sign_in_handover.dart';

/// Interfaces only — no vendor imports. Each of these throws by default and
/// is overridden with a concrete implementation in `main()`, exactly as
/// `explore_providers.dart` does for the map.
///
/// The throw is deliberate: a provider declares a slot, not a thing. If one
/// is ever read without being filled, it fails loudly at startup rather than
/// silently handing back a null.
final authRepositoryProvider = Provider<AuthRepository>(
    (ref) => throw UnimplementedError('overridden in main()'));

final onboardingStateRepositoryProvider = Provider<OnboardingStateRepository>(
    (ref) => throw UnimplementedError('overridden in main()'));

final signInHandoverProvider = Provider<SignInHandover>(
    (ref) => throw UnimplementedError('overridden in main()'));

/// The onboarding flag as read from disk once at startup, so the router can
/// make a synchronous redirect decision instead of awaiting a Future on
/// every navigation.
final initialOnboardingCompleteProvider = Provider<bool>(
    (ref) => throw UnimplementedError('overridden in main()'));

class OnboardingCompleteNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(initialOnboardingCompleteProvider);

  /// Persists the flag, then flips in-memory state so the router redirects.
  Future<void> markDone() async {
    await ref.read(onboardingStateRepositoryProvider).markComplete();
    state = true;
  }
}

final onboardingCompleteProvider =
    NotifierProvider<OnboardingCompleteNotifier, bool>(
        OnboardingCompleteNotifier.new);

/// Sign-in plus the one-time handover, kept together so no screen has to
/// remember to run the second half.
class SignInController {
  final AuthRepository _auth;
  final SignInHandover _handover;
  const SignInController(this._auth, this._handover);

  Future<void> signIn() async {
    final user = await _auth.signInWithGoogle();
    await _handover.run(user);
  }
}

final signInControllerProvider = Provider<SignInController>((ref) =>
    SignInController(
      ref.watch(authRepositoryProvider),
      ref.watch(signInHandoverProvider),
    ));
