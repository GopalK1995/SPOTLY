import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/friend.dart';
import '../../shared/models/spotly_user.dart';
import '../../shared/repositories/friend_repository.dart';
import '../auth/auth_providers.dart';

/// Overridden in `main()`. Interface only here — no vendor imports in feature
/// code.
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
