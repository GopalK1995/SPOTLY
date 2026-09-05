import 'package:flutter/material.dart';

import '../../shared/widgets/empty_state.dart';

/// Placeholder for the Friends tab. Built in a later phase.
class FriendsScreen extends StatelessWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.people_alt_rounded,
          title: 'Friends',
          message:
              'Coming soon — connect with friends and compare '
              'discoveries.',
        ),
      ),
    );
  }
}
