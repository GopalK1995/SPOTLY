import '../progress.dart';

/// Everything the profile header needs, computed once.
///
/// A value type rather than six separate providers because these numbers are
/// read together and must agree with each other: a level that came from one
/// read and an XP total that came from another can disagree by a sighting,
/// and the bar then renders past its own label.
class ProgressSummary {
  final int xp;
  final int seeds;
  final int streak;
  final int bestStreak;

  /// Whether anything has been logged on the user's own calendar day yet.
  ///
  /// Separate from [streak] on purpose: the streak deliberately survives an
  /// empty morning, so it cannot also answer "is today done".
  final bool activeToday;

  /// Which of the last seven days had activity, as [CalendarDay] ordinals.
  ///
  /// Carried here rather than fetched by the streak widget so the bars and
  /// the number above them come from the same read. Two queries a frame apart
  /// can render "12 day streak" over a row with a gap in it.
  final Set<int> recentActive;

  const ProgressSummary({
    required this.xp,
    required this.seeds,
    required this.streak,
    required this.bestStreak,
    required this.activeToday,
    this.recentActive = const {},
  });

  static const empty = ProgressSummary(
    xp: 0,
    seeds: 0,
    streak: 0,
    bestStreak: 0,
    activeToday: false,
  );

  int get level => Progress.levelFor(xp);
  int get toNextLevel => Progress.toNextLevel(xp);
  double get levelFraction => Progress.levelFraction(xp);
  int get levelFloor => Progress.xpForLevel(level);
  int get levelCeiling => Progress.xpForLevel(level + 1);

  @override
  bool operator ==(Object other) =>
      other is ProgressSummary &&
      other.xp == xp &&
      other.seeds == seeds &&
      other.streak == streak &&
      other.bestStreak == bestStreak &&
      other.activeToday == activeToday &&
      _sameSet(other.recentActive, recentActive);

  static bool _sameSet(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);

  @override
  int get hashCode => Object.hash(
    xp,
    seeds,
    streak,
    bestStreak,
    activeToday,
    Object.hashAllUnordered(recentActive),
  );

  @override
  String toString() =>
      'ProgressSummary(xp: $xp, level: $level, seeds: $seeds, '
      'streak: $streak, best: $bestStreak, activeToday: $activeToday)';
}
