import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/models/collection_summary.dart';
import '../../shared/models/earned_badge.dart';
import '../../shared/models/species.dart';
import '../explore/explore_providers.dart';
import '../friends/friend_providers.dart';
import 'collection_providers.dart';
import 'widgets/badge_wall.dart';
import 'widgets/collection_stats.dart';
import 'widgets/species_shelf.dart';
import '../../shared/widgets/motion.dart';

/// Your field guide — PRD §18.
///
/// Shows only what *you* discovered. Phase 5 stopped the sign-in handover
/// claiming the seeded animals, so a new user's guide is genuinely empty and
/// fills as they capture.
class DiscoveriesScreen extends ConsumerWidget {
  /// Whose guide to show. Null means the signed-in user's own, which is how
  /// the Discoveries tab uses it; the Friends tab passes a friend's id.
  final String? userId;

  const DiscoveriesScreen({super.key, this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMine = userId == null;
    final viewing = userId ?? ref.watch(myUserIdProvider);

    // A family cannot be watched without a key, so the signed-out case is
    // handled here rather than inside the provider.
    if (viewing == null) {
      return const Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(child: _Message('Sign in to start your field guide.')),
      );
    }

    final summary = ref.watch(collectionSummaryProvider(viewing));
    final species = ref.watch(speciesByIdProvider);
    final badges = ref.watch(badgesProvider(viewing));

    return Scaffold(
      backgroundColor: AppColors.bg,
      // A friend's guide is pushed, so it needs a way back and a name. Your
      // own is a tab, and a tab with a back button is a bug.
      appBar: isMine
          ? null
          : AppBar(
              backgroundColor: AppColors.bg,
              elevation: 0,
              foregroundColor: AppColors.text,
              title: Text(_friendName(ref, viewing) ?? 'Field guide'),
            ),
      body: SafeArea(
        bottom: false,
        child: summary.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const _Message('Could not load this field guide.'),
          data: (s) => s == null
              ? const _Message('Could not load this field guide.')
              : _Guide(
                  summary: s,
                  badges: badges.value ?? const [],
                  // The shelf cards need species for their rarity ring. An
                  // empty map while it loads is fine: the ring falls back to
                  // the primary colour rather than blocking the whole screen.
                  species: species.value ?? const {},
                  isMine: isMine,
                ),
        ),
      ),
    );
  }

  /// The friend's display name, or null if it has not loaded.
  ///
  /// A title is worth waiting a frame for; the screen must not fail because a
  /// name has not arrived.
  String? _friendName(WidgetRef ref, String id) {
    for (final f in ref.watch(friendsProvider).value ?? const []) {
      if (f.user.id == id) return f.user.displayName;
    }
    return null;
  }
}

class _Message extends StatelessWidget {
  final String text;
  const _Message(this.text);

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

class _Guide extends StatelessWidget {
  final CollectionSummary summary;
  final Map<String, Species> species;
  final List<EarnedBadge> badges;
  final bool isMine;

  const _Guide({
    required this.summary,
    required this.species,
    required this.badges,
    required this.isMine,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 14),
          child: Text(
            isMine ? 'YOUR FIELD GUIDE' : 'THEIR FIELD GUIDE',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              letterSpacing: 1.2,
              color: AppColors.text,
            ),
          ),
        ),
        CollectionStats(
          discovered: summary.discovered,
          speciesCollected: summary.speciesCollected,
          speciesTotal: summary.speciesTotal,
          areas: summary.areasExplored,
        ),
        const SizedBox(height: 10),
        if (summary.isEmpty)
          _EmptyGuide(isMine: isMine)
        else
          // Staggered, so the guide deals itself out rather than appearing
          // whole. The shelves are the content of the screen; everything
          // above them is a header.
          StaggeredList(
            children: [
              for (final shelf in summary.shelves)
                SpeciesShelf(shelf: shelf, species: species),
            ],
          ),
        // Your badges live on Profile since Phase 7; a friend's live here,
        // because Profile can only ever show your own. Removing the wall from
        // both places would delete the only way to see a friend's.
        if (!isMine && badges.isNotEmpty) ...[
          const SizedBox(height: 10),
          BadgeWall(badges: badges),
        ],
      ],
    );
  }
}

/// The state a new user sees first.
///
/// Deliberately not an error and deliberately not a spinner: an empty guide is
/// correct, and the stats above stay visible at zero to say so. One line
/// points at the camera, because that is the only thing to do next.
class _EmptyGuide extends StatelessWidget {
  /// The copy is addressed to the reader. On someone else's guide, inviting
  /// them to use a camera they do not have is nonsense, so it has two voices.
  final bool isMine;

  const _EmptyGuide({required this.isMine});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(32, 44, 32, 48),
      child: Column(
        children: [
          Icon(
            Icons.collections_bookmark_outlined,
            size: 46,
            color: AppColors.primary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 18),
          Text(
            isMine
                ? 'Spot your first animal to start your field guide.'
                : 'They have not added any discoveries yet.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15.5, height: 1.45),
          ),
          const SizedBox(height: 8),
          Text(
            isMine
                ? 'Everything you discover shows up here, grouped by species.'
                : 'When they do, their animals will show up here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}
