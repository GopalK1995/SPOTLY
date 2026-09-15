import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/onboarding_scaffold.dart';
import '../../../shared/widgets/spotly_button.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 1,
      icon: Icons.explore,
      title: 'Every street is a field guide',
      body:
          'Spot an animal, photograph it, and put it on the map. '
          'Someone else will find it tomorrow and confirm your sighting.',
      action: SpotlyButton(
        label: 'Start Exploring',
        onPressed: () => context.go('/signin'),
      ),
    );
  }
}
