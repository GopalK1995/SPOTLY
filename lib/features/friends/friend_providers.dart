import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/animal.dart';
import '../../shared/models/friend.dart';
import '../../shared/models/spotly_user.dart';
import '../../shared/repositories/friend_repository.dart';
import '../../shared/utils/distance_bucket.dart';
import '../auth/auth_providers.dart';
import '../explore/explore_providers.dart';
import '../../shared/repositories/people_directory.dart';

/// Overridden in `main()`. Interface only here — no vendor imports in feature
/// code.
/// Overridden in `main()`. Searching reaches the network, so it is separate
/// from [friendRepositoryProvider], whose other methods cannot fail.
final peopleDirectoryProvider = Provider<PeopleDirectory>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

final friendRepositoryProvider = Provider<FriendRepository>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

final friendsProvider = FutureProvider<List<Friend>>((ref) async {
  final user = ref.watch(authRepositoryProvider).currentUser;
  if (user == null) return const [];
  return ref.watch(friendRepositoryProvider).friendsOf(user.id);
});

final addableProvider = FutureProvider<List<SpotlyUser>>((ref) async {
  final user = ref.watch(authRepositoryProvider).currentUser;
  if (user == null) return const [];
  return ref.watch(friendRepositoryProvider).addable(user.id);
});

/// One friend's animal, close enough to be worth walking to.
typedef NearbyFind = ({Animal animal, Friend friend, DistanceBucket bucket});

/// Friends' animals near you — PRD §14's "Bruno is nearby".
///
/// Composed from `nearbyAnimalsProvider` and [friendsProvider] rather than a
/// new repository method: both already exist, and a third query would be a
/// third thing to keep in step with the ownership rule.
final nearbyFriendAnimalsProvider = FutureProvider<List<NearbyFind>>((
  ref,
) async {
  final friends = await ref.watch(friendsProvider.future);
  if (friends.isEmpty) return const [];

  final byId = {for (final f in friends) f.user.id: f};
  final animals = await ref.watch(nearbyAnimalsProvider.future);
  final centre = await ref.watch(mapCentreProvider.future);

  final out = <NearbyFind>[];
  for (final a in animals) {
    final friend = byId[a.createdBy];
    if (friend == null) continue;

    final bucket = bucketFor(metresBetween(centre, a.approxLocation));
    // Too far to be worth walking to. Omitted rather than shown without a
    // distance, which would read as an unanswered question.
    if (bucket == null) continue;

    out.add((animal: a, friend: friend, bucket: bucket));
  }

  out.sort(
    (x, y) => metresBetween(
      centre,
      x.animal.approxLocation,
    ).compareTo(metresBetween(centre, y.animal.approxLocation)),
  );

  // Three at most: this is a prompt to go outside, not a list to browse (§16).
  return out.take(3).toList();
});
