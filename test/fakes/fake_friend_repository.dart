import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/friend_repository.dart';

class FakeFriendRepository implements FriendRepository {
  final List<Friend> friends;
  final List<SpotlyUser> people;

  /// Records what was added so a test can assert on it.
  final added = <(String, String)>[];

  FakeFriendRepository({List<Friend>? friends, List<SpotlyUser>? addable})
    : friends = friends ?? [],
      people = addable ?? [];

  @override
  Future<List<Friend>> friendsOf(String userId) async => friends;

  @override
  Future<List<SpotlyUser>> addable(String userId) async => people;

  @override
  Future<void> add(String userId, String friendUserId) async =>
      added.add((userId, friendUserId));
}

/// Fails every call, for exercising the Friends tab's error state.
class ThrowingFriendRepository implements FriendRepository {
  @override
  Future<List<Friend>> friendsOf(String userId) async =>
      throw Exception('no database');
  @override
  Future<List<SpotlyUser>> addable(String userId) async =>
      throw Exception('no database');
  @override
  Future<void> add(String userId, String friendUserId) async =>
      throw Exception('no database');
}
