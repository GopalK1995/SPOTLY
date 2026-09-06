import 'spotly_user.dart';

/// The prefix `seedIfEmpty` gives its invented discoverers.
///
/// Lives here rather than in the seed because it is now a *rule* — the thing
/// that decides whether a friendship may leave the device — and Phase 8 will
/// read it from the domain layer, not from a database seeder.
const seedUserPrefix = 'seed-u-';

/// Someone you have added.
///
/// Carries the whole [SpotlyUser] rather than an id, because every screen that
/// shows a friend shows their name, and re-resolving ids per row is how a list
/// ends up doing a query per item.
class Friend {
  final String id;
  final SpotlyUser user;
  final DateTime since;

  const Friend({required this.id, required this.user, required this.since});

  /// Whether Phase 8 may upload this friendship.
  ///
  /// **Derived, never stored.** Arun, Priya, Rahul and Meera do not exist, and
  /// a stored flag saying so would be a second copy of a fact the row already
  /// carries — the shape of bug Phases 4 and 5 spent eleven tasks removing.
  bool get syncable => !user.id.startsWith(seedUserPrefix);
}
