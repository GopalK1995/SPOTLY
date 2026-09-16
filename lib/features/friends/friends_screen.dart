import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../auth/auth_providers.dart';
import 'friend_providers.dart';
import 'widgets/friend_row.dart';
import 'widgets/nearby_prompt.dart';
import 'widgets/people_search.dart';

/// People, and their animals — PRD §16.
///
/// Deliberately not a feed. §16's line is that social features exist to
/// encourage real-world discovery, so this is a list you tap into rather than
/// a stream you scroll: no timestamps, no activity, no counts of anything
/// social.
class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final friends = ref.watch(friendsProvider);
    final addable = ref.watch(addableProvider);

    // Either one failing is the same story to the reader.
    if (friends.hasError || addable.hasError) {
      return const Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(child: _Message('Could not load your friends.')),
      );
    }

    if (friends.isLoading || addable.isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }

    final nearby = ref.watch(nearbyFriendAnimalsProvider);
    final mine = friends.value ?? const [];
    final others = addable.value ?? const [];

    Future<void> add(String id) async {
      final me = ref.read(authRepositoryProvider).currentUser;
      if (me == null) return;
      await ref.read(friendRepositoryProvider).add(me.id, id);
      // What moves someone between the two lists without a restart.
      ref.invalidate(friendsProvider);
      ref.invalidate(addableProvider);
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            // Above the friend list on purpose: the point of the tab is to
            // send you outside, not to browse people (§16).
            if ((nearby.value ?? const []).isNotEmpty) ...[
              NearbyPrompt(finds: nearby.value!),
              const SizedBox(height: 10),
            ],
            if (mine.isNotEmpty) ...[
              const _Heading('FRIENDS'),
              Container(
                color: AppColors.surface,
                child: Column(
                  children: [
                    for (final f in mine)
                      FriendRow(
                        user: f.user,
                        // Their field guide — Phase 5's screen, given a user.
                        onTap: () =>
                            GoRouter.of(context).push('/friends/${f.user.id}'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            const _Heading('ADD SOMEONE'),
            PeopleSearch(onAdd: add),

            // The seeded discoverers, still addable so the app has something
            // to demonstrate on a fresh install with nobody else signed up.
            if (others.isNotEmpty) ...[
              const _Heading('ALSO ON THIS DEVICE'),
              Container(
                color: AppColors.surface,
                child: Column(
                  children: [
                    for (final u in others)
                      FriendRow(user: u, onAdd: () => add(u.id)),
                  ],
                ),
              ),
              const _Limit(),
            ],
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
    child: Text(
      text,
      style: const TextStyle(
        fontWeight: FontWeight.w800,
        fontSize: 13,
        letterSpacing: 1.1,
        color: AppColors.text,
      ),
    ),
  );
}

/// The honest limit, said once.
///
/// Without it, four people you have never met read as a bug. With it, they
/// read as what they are: the discoverers whose animals are already on the
/// map. Deliberately avoids the word "phase" — the reader is a user, not a
/// contributor.
/// What the seeded discoverers are, now that real people can be added.
///
/// The copy this replaces said adding real people was "coming soon", which was
/// true when it was written and is a lie now. A stale promise is worse than no
/// promise: it tells someone the feature they just used does not exist.
class _Limit extends StatelessWidget {
  const _Limit();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(24, 16, 24, 0),
    child: Text(
      'These discoverers came with the app, so the map has something on it '
      'before anyone you know joins. Their animals stay on this device.',
      style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.muted),
    ),
  );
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
