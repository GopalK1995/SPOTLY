/// Which rows are real, and which the app invented.
///
/// This stopped being a matter of honesty in Phase 8 and became one of
/// correctness. Seeded animals carry the ids `a1` through `a30` on **every
/// install**. If one device uploaded `a12`, it would collide with the `a12`
/// that thirty other devices also believe is theirs, and the first writer
/// would own an animal everybody else can see but nobody else can edit.
///
/// So this is a guard with tests, not a comment asking people to be careful.
abstract final class SyncIdentity {
  /// Seeded discoverers, written by `seedIfEmpty`.
  ///
  /// The prefix is chosen not to collide with a Supabase user id, which is a
  /// UUID and can never start with these characters.
  static const seedUserPrefix = 'seed-';

  /// Seeded animals: `a` followed only by digits.
  ///
  /// Deliberately NOT a prefix match on `a`. Real captures before Phase 8 are
  /// `a-<microseconds>`, which starts with `a` too — matching on the prefix
  /// alone would silently refuse to sync every discovery the user has already
  /// made, and it would look exactly like sync not being implemented yet.
  static final _seededAnimalId = RegExp(r'^a\d+$');

  /// Seeded species and badges, which are reference data reconciled locally
  /// on every launch and never pushed at all.
  static final _seededSpeciesId = RegExp(r'^s\d+$');

  static bool isSeedUser(String userId) => userId.startsWith(seedUserPrefix);

  static bool isSeedAnimal(String animalId) =>
      _seededAnimalId.hasMatch(animalId);

  static bool isSeedSpecies(String speciesId) =>
      _seededSpeciesId.hasMatch(speciesId);

  /// Whether anything about this row means it must never leave the device.
  ///
  /// Takes both ids because either one alone is insufficient: a real user can
  /// confirm a sighting on a seeded animal, and a seeded user owns animals
  /// whose ids look real in a database that has been through a migration.
  static bool mustNotSync({String? userId, String? animalId}) =>
      (userId != null && isSeedUser(userId)) ||
      (animalId != null && isSeedAnimal(animalId));
}
