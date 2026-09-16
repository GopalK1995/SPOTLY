import '../models/spotly_user.dart';

/// Finding real people to add.
///
/// Separate from [FriendRepository] because that reads the device and this
/// reaches the network, and because they fail differently: a local list is
/// always available while a search can time out, return nothing, or be
/// refused. Folding a network call into a repository whose other methods
/// cannot fail is how a screen ends up with no way to say "no signal".
abstract interface class PeopleDirectory {
  /// The fewest characters that will be searched.
  ///
  /// A search on one letter returns most of the user base, which turns "add a
  /// friend" into "browse everyone who uses this app". Spotly's own Phase 6
  /// listed every user on the device, which was harmless when they were four
  /// invented people and is not once they are real.
  ///
  /// Three is a compromise, not a guarantee: someone determined enough can
  /// still enumerate. It stops idle browsing, which is what it is for.
  static const minQueryLength = 3;

  /// People whose display name matches [query], excluding [excludingUserId].
  ///
  /// Returns empty for a query shorter than [minQueryLength] rather than
  /// throwing: the caller is a text field, and typing the first letter of a
  /// name is not an error.
  ///
  /// **Never throws.** A search that fails returns empty, and the screen says
  /// so; a thrown exception inside a keystroke handler is a crash.
  Future<List<SpotlyUser>> search({
    required String query,
    required String excludingUserId,
  });
}
