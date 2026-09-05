import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth_providers.dart';
import '../widgets/onboarding_scaffold.dart';

/// The sign-in wall. One provider, no skip: every discovery needs an owner,
/// so there is no anonymous path to defend later.
///
/// No navigation on success — the router's redirect moves us on when auth
/// state changes. Pushing a route here as well would double-navigate.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(signInControllerProvider).signIn();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'We could not sign you in. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 2,
      icon: Icons.account_circle,
      title: 'Claim your discoveries',
      body: 'Sign in so the animals you find stay yours — on every device.',
      action: FilledButton.icon(
        onPressed: _busy ? null : _signIn,
        icon: _busy
            ? const SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.login),
        label: const Text('Continue with Google'),
      ),
      secondary: _error == null
          ? null
          : Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
    );
  }
}
