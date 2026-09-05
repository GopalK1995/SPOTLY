import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Shown while `main()` restores the Supabase session. The router replaces
/// it as soon as auth state resolves — there is no timer here, because a
/// fake delay is the thing that makes apps feel slow.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.pets, size: 96, color: Colors.white),
            const SizedBox(height: 20),
            Text(
              'Spotly',
              style: text.displaySmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Discover life around you.',
              style: text.bodyLarge?.copyWith(
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
