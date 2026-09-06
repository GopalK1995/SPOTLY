import '../models/friend.dart';
import '../models/spotly_user.dart';

/// Friends, and the people you could add.
///
/// One repository for both, because both come from the `users` table. Two
/// repositories reading one table is how they end up disagreeing about who
/// exists.
abstract interface class FriendRepository {
  Future<List<Friend>> friendsOf(String userId);

  /// Everyone who is neither [userId] nor already their friend.
  Future<List<SpotlyUser>> addable(String userId);

  /// Records a friendship. Idempotent: adding twice leaves one row.
  Future<void> add(String userId, String friendUserId);
}
