import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/calendar_day.dart';

/// The streak, drawn as the last seven days.
///
/// A number alone teaches nothing: "12 day streak" does not tell you whether
/// today is done, and that is the only actionable fact on the card. Seven
/// bars answer both at once.
class StreakWeek extends StatelessWidget {
  final int streak;
  final int bestStreak;

  /// Which days in the window had activity.
  final Set<int> activeOrdinals;

  final CalendarDay today;

  const StreakWeek({
    super.key,
    required this.streak,
    required this.bestStreak,
    required this.activeOrdinals,
    required this.today,
  });

  /// The seven days ending today, oldest first.
  List<CalendarDay> get _window =>
      List.generate(7, (i) => today.plus(i - 6));

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 11, 16, 11),
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                size: 24,
                color: AppColors.streak,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Fredoka',
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                ),
              ),
              // Only once there is a record worth beating. "Best 1" next to
              // "1 day streak" is noise.
              if (bestStreak > streak && bestStreak > 1)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.streakWash,
                    // The border is what makes this a chip. The fill alone is
                    // 1.02 against the surface -- see AppColors.streakWash.
                    border: Border.all(color: AppColors.streak),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    'Best $bestStreak',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.streakOnDark,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              for (final day in _window) ...[
                Expanded(child: _DayBar(day: day, today: today, active: activeOrdinals.contains(day.ordinal))),
                if (day.ordinal != today.ordinal) const SizedBox(width: 6),
              ],
            ],
          ),
        ],
      ),
    );
  }

  String get _headline => switch (streak) {
    0 => 'No streak yet',
    1 => '1 day streak',
    _ => '$streak day streak',
  };
}

class _DayBar extends StatelessWidget {
  final CalendarDay day;
  final CalendarDay today;
  final bool active;

  const _DayBar({required this.day, required this.today, required this.active});

  /// Single-letter weekday labels, from the day number.
  ///
  /// Derived arithmetically rather than through DateTime.weekday so the label
  /// cannot disagree with the bar above it: both come from the same ordinal.
  /// Day 0 of this count was a Monday.
  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final isToday = day.ordinal == today.ordinal;
    // CalendarDay 0 is a Monday in this day numbering; `% 7` on a positive
    // ordinal is safe.
    final letter = _letters[(day.ordinal + 0) % 7];

    return Column(
      children: [
        Container(
          height: 30,
          decoration: BoxDecoration(
            color: active ? AppColors.streak : null,
            borderRadius: BorderRadius.circular(9),
            // Today, unlogged, is an outline rather than an empty fill: an
            // open box reads as "still available", a grey box reads as
            // "missed", and at nine in the morning only one of those is true.
            border: active
                ? null
                : Border.all(
                    color: AppColors.border,
                    width: isToday ? 2 : 1,
                    strokeAlign: BorderSide.strokeAlignInside,
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          letter,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: isToday ? AppColors.text : AppColors.muted,
          ),
        ),
      ],
    );
  }
}
