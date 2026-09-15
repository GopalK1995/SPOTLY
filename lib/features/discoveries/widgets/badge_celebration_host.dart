import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/earned_badge.dart';
import '../collection_providers.dart';
import 'badge_celebration.dart';

/// Wraps the app shell and puts a celebration over it when one is earned.
///
/// At the shell rather than on the Profile tab, because a badge unlocks from
/// whatever you were doing — confirming a sighting on the map, opening your
/// guide — and the celebration should meet you there.
class BadgeCelebrationHost extends ConsumerStatefulWidget {
  final Widget child;

  const BadgeCelebrationHost({super.key, required this.child});

  @override
  ConsumerState<BadgeCelebrationHost> createState() =>
      _BadgeCelebrationHostState();
}

class _BadgeCelebrationHostState extends ConsumerState<BadgeCelebrationHost> {
  /// A queue, not a single slot.
  ///
  /// Two badges can cross their thresholds on the same sighting, and the
  /// second one replacing the first mid-animation would mean the user never
  /// learns they earned it.
  final _queue = <EarnedBadge>[];
  StreamSubscription<EarnedBadge>? _sub;

  @override
  void initState() {
    super.initState();
    // Listened once here rather than watched in build: a rebuild must not
    // resubscribe, or one badge would be celebrated as many times as this
    // widget has rebuilt.
    _sub = ref.read(milestoneWatcherProvider).celebrations.listen(_enqueue);
  }

  void _enqueue(EarnedBadge badge) {
    if (!mounted) return;
    // Guarded because the watcher is per-launch and a provider refresh could
    // replay one: the same badge twice in a row is a bug the user would read
    // as the app being broken.
    if (_queue.any((b) => b.id == badge.id)) return;
    setState(() => _queue.add(badge));
  }

  void _dismiss() {
    if (_queue.isEmpty) return;
    setState(() => _queue.removeAt(0));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (_queue.isNotEmpty)
        Positioned.fill(
          child: BadgeCelebration(
            // Keyed by badge, so draining the queue rebuilds the overlay from
            // scratch and the second badge gets its own entrance rather than
            // inheriting the first one's finished animation.
            key: ValueKey(_queue.first.id),
            badge: _queue.first,
            onDismiss: _dismiss,
          ),
        ),
    ],
  );
}
