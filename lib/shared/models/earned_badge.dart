/// One badge, with how far along you are.
///
/// [earned] is **derived** from [progress] and [target] rather than stored, so
/// it cannot disagree with your data. [earnedAt] is the one thing written
/// down, because a moment is not recomputable — and if the row is missing, the
/// badge is still earned, just undated.
///
/// That asymmetry is the whole design: a lost row costs a date, never a badge.
class EarnedBadge {
  final String id, name, description, icon;

  final int progress;
  final int target;

  /// True when the criterion needs a feature that does not exist yet, so the
  /// screen can say "coming with Friends" instead of showing 0/10 forever.
  final bool locked;

  final DateTime? earnedAt;

  const EarnedBadge({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.progress,
    required this.target,
    required this.locked,
    this.earnedAt,
  });

  bool get earned => !locked && target > 0 && progress >= target;

  EarnedBadge withDate(DateTime at) => EarnedBadge(
    id: id,
    name: name,
    description: description,
    icon: icon,
    progress: progress,
    target: target,
    locked: locked,
    earnedAt: at,
  );
}
