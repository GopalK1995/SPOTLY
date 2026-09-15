import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../auth_providers.dart';
import '../widgets/onboarding_scaffold.dart';
import '../../../shared/widgets/spotly_button.dart';

/// Final onboarding step. Pre-fills the display name from the Google
/// account and marks onboarding complete, which is what lets the router
/// redirect to Explore.
///
/// No photo upload here: that needs Supabase Storage, which is a Phase 8
/// concern. Google's avatar URL is used as-is.
class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  late final TextEditingController _name;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authRepositoryProvider).currentUser;
    _name = TextEditingController(text: user?.displayName ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// First character of the name, or '?' — used when the account has no
  /// Google photo.
  static String _initial(String? name) {
    final trimmed = name?.trim() ?? '';
    return trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();
  }

  Future<void> _finish() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Pick a name other spotters will see');
      return;
    }
    // Marking complete flips onboardingCompleteProvider, and the router's
    // redirect takes us to Explore. No navigation call here.
    await ref.read(onboardingCompleteProvider.notifier).markDone();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authRepositoryProvider).currentUser;
    return OnboardingScaffold(
      step: 5,
      icon: Icons.badge,
      title: 'What should we call you?',
      body: 'This is the name shown on the animals you discover.',
      action: Column(
        children: [
          // Google's avatar, shown but not editable — uploading a new one
          // needs Supabase Storage, which is Phase 8. Falls back to an
          // initial so a photo-less account still looks finished.
          CircleAvatar(
            radius: 36,
            backgroundColor: AppColors.primary.withValues(alpha: 0.15),
            foregroundImage: user?.photoUrl == null
                ? null
                : NetworkImage(user!.photoUrl!),
            child: Text(
              _initial(user?.displayName),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _name,
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              hintText: 'Your name',
              errorText: _error,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SpotlyButton(label: 'Start spotting', onPressed: _finish),
        ],
      ),
    );
  }
}
