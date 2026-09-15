import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../explore/explore_providers.dart';
import '../widgets/onboarding_scaffold.dart';
import '../../../shared/widgets/spotly_button.dart';

/// Explains why Spotly wants location before triggering the OS prompt.
///
/// A denial is not a dead end: the map falls back to `defaultCentre`, so
/// the flow continues either way.
class LocationScreen extends ConsumerStatefulWidget {
  const LocationScreen({super.key});

  @override
  ConsumerState<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends ConsumerState<LocationScreen> {
  bool _denied = false;

  Future<void> _request() async {
    final granted = await ref.read(locationServiceProvider).ensurePermission();
    if (!mounted) return;
    if (granted) {
      context.go('/onboarding/camera');
    } else {
      setState(() => _denied = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 3,
      icon: Icons.my_location,
      title: 'Find what is around you',
      body:
          'Spotly uses your location to show animals spotted nearby and to '
          'place your own discoveries on the map.',
      action: SpotlyButton(label: 'Enable location', onPressed: _request),
      secondary: _denied
          ? Column(
              children: [
                const Text(
                  'No problem — the map will open on a default area. '
                  'You can turn location on later in Settings.',
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: () => context.go('/onboarding/camera'),
                  child: const Text('Continue'),
                ),
              ],
            )
          : null,
    );
  }
}
