import 'package:flutter/material.dart';

import '../../shared/widgets/empty_state.dart';

/// Placeholder for the Discoveries tab. Built in a later phase.
class DiscoveriesScreen extends StatelessWidget {
  const DiscoveriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.collections_bookmark_rounded,
          title: 'Discoveries',
          message:
              'Coming soon — every animal you\'ve spotted will show up '
              'here.',
        ),
      ),
    );
  }
}
