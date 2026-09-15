import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/onboarding_scaffold.dart';
import '../../../shared/widgets/spotly_button.dart';

/// Explains the camera without requesting it.
///
/// Deliberate deviation from PRD §9: capture does not exist until Phase 3,
/// and a permission requested long before it is used is usually denied —
/// and a denial is far stickier than a prompt asked in context. The real
/// request happens at first capture.
class CameraScreen extends StatelessWidget {
  const CameraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 4,
      icon: Icons.photo_camera,
      title: 'Your camera is the field notebook',
      body:
          'When you spot an animal, a photo is what turns it into a '
          'discovery. We will ask for camera access the first time you '
          'capture one.',
      action: SpotlyButton(
        label: 'Sounds good',
        onPressed: () => context.go('/onboarding/profile'),
      ),
      secondary: TextButton(
        onPressed: () => context.go('/onboarding/profile'),
        child: const Text('Maybe later'),
      ),
    );
  }
}
