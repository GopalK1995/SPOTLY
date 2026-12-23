/// What each action is worth, and the shape of a ledger id.
///
/// One place, because these numbers are an economy: changing what a
/// confirmation pays without seeing what a discovery pays is how a game ends
/// up rewarding the cheap action more than the real one.
abstract final class Rewards {
  // Discovering an animal nobody has logged before. The largest single award
  // in the app, because it is the thing the app exists for.
  static const discoveryXp = 50;
  static const discoverySeeds = 10;

  /// Finding an animal somebody else already logged.
  ///
  /// Deliberately well under a discovery, and deliberately not zero: a
  /// confirmation is what makes another person's sighting trustworthy, and
  /// the app needs people to do it.
  static const confirmationXp = 20;
  static const confirmationSeeds = 5;

  /// The first time a species appears in your guide.
  ///
  /// Paid on top of the discovery or confirmation that triggered it, which is
  /// why it is modest. The reward for a new species is mostly the card.
  static const newSpeciesXp = 40;
  static const newSpeciesSeeds = 10;

  /// Logging a health observation, of any verdict.
  ///
  /// Paid for "healthy" exactly as for "injured". Paying more for a bad
  /// verdict would put a thumb on the scale of the one dataset in this app
  /// that has to stay honest.
  static const healthNoteXp = 10;
  static const healthNoteSeeds = 0;

  /// Currencies, as stored.
  static const xp = 'xp';
  static const seed = 'seed';

  /// Reasons, as stored. A closed set: these strings reach the user.
  static const reasonDiscovery = 'discovery';
  static const reasonConfirmation = 'confirmation';
  static const reasonNewSpecies = 'new_species';
  static const reasonHealthNote = 'health_note';
  static const reasonQuest = 'quest';
  static const reasonBadge = 'badge';

  /// The ledger's primary key for one award.
  ///
  /// Deterministic, and that is the whole point: awarding the same thing
  /// twice writes the same key, and an insert-or-ignore makes the second
  /// write do nothing. Without this, a retried sync, a rebuilt screen or a
  /// double tap each pay out again, and XP totals drift upward in a way
  /// nothing can later untangle.
  static String ledgerId({
    required String currency,
    required String reason,
    required String refId,
  }) => '$currency:$reason:$refId';
}
