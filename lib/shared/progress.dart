import 'dart:math' as math;

import 'calendar_day.dart';

/// Levels, streaks and the arithmetic behind them.
///
/// Pure, and separate from the database, because these are the numbers the
/// user sees on their own profile and getting one wrong is both the most
/// visible kind of bug and the easiest to ship: every function here has a
/// plausible-looking off-by-one that renders fine.
abstract final class Progress {
  /// How much the first level costs. Each level costs [_step] more than the
  /// last, so the thresholds are 0, 100, 300, 600, 1000, 1500, 2100 ...
  static const _step = 100;

  /// The total XP needed to reach [level], where level 1 is the start.
  ///
  /// Closed form rather than a loop: `_step * n * (n - 1) / 2` is the
  /// triangular number, and a loop here would be a loop on every rebuild of
  /// the profile screen.
  static int xpForLevel(int level) {
    if (level <= 1) return 0;
    return _step * level * (level - 1) ~/ 2;
  }

  /// The level [xp] buys. Never below 1.
  ///
  /// The inverse of [xpForLevel], solved rather than searched:
  ///
  ///     step * n(n-1)/2 <= xp   =>   n <= (1 + sqrt(1 + 8*xp/step)) / 2
  ///
  /// The boundary is the only place this could go wrong, and it cannot: at a
  /// threshold the discriminant is `1 + 4n(n-1)`, which is exactly `(2n-1)^2`,
  /// and every integer involved sits far inside the range a double holds
  /// exactly. The sqrt lands ON the integer rather than a hair below it, so
  /// nobody is demoted at the instant they level up.
  ///
  /// A rounding guard was written here first. A mutation test deleted it and
  /// nothing failed, at any level up to 2000, because of the identity above.
  /// It is gone rather than kept as untested reassurance.
  static int levelFor(int xp) {
    if (xp <= 0) return 1;
    return ((1 + math.sqrt(1 + 8 * xp / _step)) / 2).floor();
  }

  /// How much more XP is needed to reach the next level.
  static int toNextLevel(int xp) =>
      xpForLevel(levelFor(math.max(xp, 0)) + 1) - math.max(xp, 0);

  /// How far through the current level [xp] is, from 0 to 1.
  static double levelFraction(int xp) {
    final safe = math.max(xp, 0);
    final level = levelFor(safe);
    final floor = xpForLevel(level);
    final ceiling = xpForLevel(level + 1);
    final span = ceiling - floor;
    if (span <= 0) return 0;
    return ((safe - floor) / span).clamp(0.0, 1.0);
  }

  /// The length of the streak ending at [today].
  ///
  /// [activeDays] is every day the user logged something, in any order, with
  /// duplicates allowed.
  ///
  /// **Today not being in the set does not break the streak.** At nine in the
  /// morning nobody has been out yet, and a streak that reads 0 until the
  /// first sighting of the day would tell a person with a 31-day run that
  /// they had lost it. The run is counted from today when today is active and
  /// from yesterday when it is not; only a gap of two clear days ends it.
  static int streak(Iterable<CalendarDay> activeDays, {required CalendarDay today}) {
    final days = activeDays.map((d) => d.ordinal).toSet();
    if (days.isEmpty) return 0;

    var cursor = days.contains(today.ordinal)
        ? today.ordinal
        : today.ordinal - 1;

    // Yesterday missing too means the streak is already over. Not counting
    // forward from an arbitrary start is what keeps this O(streak) rather
    // than O(history).
    if (!days.contains(cursor)) return 0;

    var length = 0;
    while (days.contains(cursor)) {
      length++;
      cursor--;
    }
    return length;
  }
}
