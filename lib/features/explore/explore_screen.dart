import 'package:flutter/material.dart';

import '../../shared/widgets/empty_state.dart';

/// Placeholder for the Explore tab.
///
/// This is where the stylised map with animal markers will live — built in
/// a later task. This screen intentionally does not import any map or
/// location package; it only renders a friendly placeholder so the shell is
/// complete and navigable today.
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.map_rounded,
          title: 'Explore',
          message: 'The map is loading soon — this is where you\'ll spot '
              'animals nearby.',
        ),
      ),
    );
  }
}
