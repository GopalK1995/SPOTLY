import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../notifications/milestone_watcher.dart';
import '../notifications/notification_providers.dart';

import '../../shared/models/collection_summary.dart';
import '../../shared/models/earned_badge.dart';
import '../../shared/repositories/collection_repository.dart';
import '../auth/auth_providers.dart';

/// Overridden in `main()`. Interface only here — no vendor imports in feature
/// code.
final collectionRepositoryProvider = Provider<CollectionRepository>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

/// A field guide, by user id.
///
/// A family since Phase 6: the Friends tab opens a friend's guide, and each
/// needs its own cache entry.
///
/// Phase 5 noted that the *repository* was already scoped for this, which was
/// true — `summary(String userId)` needed no new method. But this provider
/// hardcoded the signed-in user, and the screen reads the provider, so the
/// reuse cost a refactor after all.
final collectionSummaryProvider =
    FutureProvider.family<CollectionSummary?, String>((ref, userId) async {
      return ref.watch(collectionRepositoryProvider).summary(userId);
    });

/// One person's badges.
///
/// Kept separate from [collectionSummaryProvider] so a slow badge evaluation
/// cannot hold up the shelves: the guide renders, the wall fills in.
/// One instance, because the watcher remembers what it has already seen.
/// A new one per rebuild would treat every read as a first look and stay
/// permanently silent.
final milestoneWatcherProvider = Provider<MilestoneWatcher>((ref) {
  final watcher = MilestoneWatcher(
    notifications: ref.watch(notificationServiceProvider),
    prefs: ref.watch(notificationPrefsProvider),
  );
  // It owns a StreamController now, so it has to be closed when the provider
  // is torn down or the analyzer's leak is a real one.
  ref.onDispose(watcher.dispose);
  return watcher;
});

final badgesProvider = FutureProvider.family<List<EarnedBadge>, String>((
  ref,
  userId,
) async {
  final badges = await ref.watch(collectionRepositoryProvider).badges(userId);

  // Fire-and-forget: a notification must never delay or fail the screen that
  // triggered it.
  unawaited(
    ref
        .read(milestoneWatcherProvider)
        .check(
          userId: userId,
          signedInUserId: ref.read(myUserIdProvider),
          badges: badges,
        ),
  );

  return badges;
});

/// The signed-in user's id, or null.
///
/// Kept separate so the screen can default to "me" without every consumer
/// repeating the auth lookup — and so the signed-out case lives in the screen,
/// since a family cannot be watched without a key.
final myUserIdProvider = Provider<String?>(
  (ref) => ref.watch(authRepositoryProvider).currentUser?.id,
);
