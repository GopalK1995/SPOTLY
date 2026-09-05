import 'package:flutter/material.dart';

import '../../shared/widgets/empty_state.dart';

/// Placeholder for the Profile tab. Built in a later phase.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.person_rounded,
          title: 'Profile',
          message:
              'Coming soon — badges, stats and settings will live '
              'here.',
        ),
      ),
    );
  }
}
