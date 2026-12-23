import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/calendar_day.dart';
import 'package:spotly/shared/progress.dart';

void main() {
  group('CalendarDay', () {
    test('consecutive dates are consecutive ordinals across a month end', () {
      final a = CalendarDay.ymd(2026, 1, 31);
      final b = CalendarDay.ymd(2026, 2, 1);
      expect(a.daysUntil(b), 1);
    });

    test('it handles the leap day', () {
      // 2024 is a leap year; 2026 is not. A streak spanning either must not
      // gain or lose a day.
      expect(CalendarDay.ymd(2024, 2, 28).daysUntil(CalendarDay.ymd(2024, 3, 1)), 2);
      expect(CalendarDay.ymd(2026, 2, 28).daysUntil(CalendarDay.ymd(2026, 3, 1)), 1);
    });

    test('it handles a century that is not a leap year', () {
      // 1900 was not a leap year, 2000 was. The rule the naive formula misses.
      expect(CalendarDay.ymd(1900, 2, 28).daysUntil(CalendarDay.ymd(1900, 3, 1)), 1);
      expect(CalendarDay.ymd(2000, 2, 28).daysUntil(CalendarDay.ymd(2000, 3, 1)), 2);
    });

    test('iso round-trips every day across a four-year span', () {
      // The inverse is derived arithmetic, which is right in the middle and
      // suspect at the ends. Checking one date would not notice.
      var day = CalendarDay.ymd(2024, 1, 1);
      final end = CalendarDay.ymd(2028, 1, 1);
      var checked = 0;
      while (day.ordinal <= end.ordinal) {
        final parsed = CalendarDay.tryParse(day.iso);
        expect(parsed, isNotNull, reason: 'could not reparse ${day.iso}');
        expect(parsed!.ordinal, day.ordinal, reason: 'round trip for ${day.iso}');
        day = day.plus(1);
        checked++;
      }
      expect(checked, greaterThan(1400), reason: 'the loop must have run');
    });

    test('iso is zero padded, so string ordering is date ordering', () {
      expect(CalendarDay.ymd(2026, 3, 7).iso, '2026-03-07');
      expect(
        CalendarDay.ymd(2026, 3, 7).iso.compareTo(CalendarDay.ymd(2026, 11, 2).iso),
        lessThan(0),
      );
    });

    test('a time of day is discarded, not rounded', () {
      // 23:59 and 00:01 on the same date are the same day. If this used UTC
      // instead of local fields, a late-evening sighting in Bangalore would
      // land on the following day and silently break the streak.
      final late = CalendarDay.of(DateTime(2026, 10, 28, 23, 59));
      final early = CalendarDay.of(DateTime(2026, 10, 28, 0, 1));
      expect(late.ordinal, early.ordinal);
    });

    test('unparseable text is null rather than an exception', () {
      expect(CalendarDay.tryParse('not-a-day'), isNull);
      expect(CalendarDay.tryParse('2026-13-01'), isNull);
      expect(CalendarDay.tryParse('2026-01'), isNull);
    });
  });

  group('levels', () {
    test('the thresholds grow, and the first is free', () {
      expect(Progress.xpForLevel(1), 0);
      expect(Progress.xpForLevel(2), 100);
      expect(Progress.xpForLevel(3), 300);
      expect(Progress.xpForLevel(4), 600);
      expect(Progress.xpForLevel(5), 1000);
    });

    test('levelFor inverts xpForLevel exactly at every boundary', () {
      // The real risk is the boundary: a sqrt landing a hair low demotes
      // somebody at the exact moment they level up, and only at that moment.
      for (var level = 1; level <= 2000; level++) {
        final at = Progress.xpForLevel(level);
        expect(Progress.levelFor(at), level, reason: 'exactly at level $level');
        expect(
          Progress.levelFor(at - 1),
          level == 1 ? 1 : level - 1,
          reason: 'one XP short of level $level',
        );
        expect(Progress.levelFor(at + 1), level, reason: 'one XP past level $level');
      }
    });

    test('nothing earned is level 1, and negative XP cannot happen but is safe', () {
      expect(Progress.levelFor(0), 1);
      expect(Progress.levelFor(-50), 1);
      expect(Progress.toNextLevel(-50), 100);
      expect(Progress.levelFraction(-50), 0);
    });

    test('toNextLevel reaches zero only by levelling up', () {
      // It must never report 0 remaining while still on the old level, which
      // renders as a full bar that refuses to advance.
      for (var xp = 0; xp < 3000; xp += 7) {
        expect(Progress.toNextLevel(xp), greaterThan(0), reason: 'at $xp XP');
      }
    });

    test('the fraction is 0 at a threshold and approaches 1 before the next', () {
      expect(Progress.levelFraction(Progress.xpForLevel(4)), 0);
      expect(Progress.levelFraction(Progress.xpForLevel(5) - 1), greaterThan(0.99));
      expect(Progress.levelFraction(450), closeTo(0.5, 0.001));
    });
  });

  group('streaks', () {
    final today = CalendarDay.ymd(2026, 10, 28);

    test('no history is no streak', () {
      expect(Progress.streak(const [], today: today), 0);
    });

    test('a run ending today counts today', () {
      final days = [today, today.plus(-1), today.plus(-2)];
      expect(Progress.streak(days, today: today), 3);
    });

    test('a morning with nothing logged yet keeps yesterday\'s streak', () {
      // The one that matters. At 9 am a 3-day streak must still read 3, not 0,
      // or the app tells someone they lost a run they are in the middle of.
      final days = [today.plus(-1), today.plus(-2), today.plus(-3)];
      expect(Progress.streak(days, today: today), 3);
    });

    test('two clear days ends it', () {
      final days = [today.plus(-2), today.plus(-3), today.plus(-4)];
      expect(Progress.streak(days, today: today), 0);
    });

    test('only the run touching today counts, not the longest run ever', () {
      final days = [
        today,
        today.plus(-1),
        // gap
        today.plus(-5),
        today.plus(-6),
        today.plus(-7),
        today.plus(-8),
      ];
      expect(Progress.streak(days, today: today), 2);
    });

    test('duplicates and unsorted input do not inflate it', () {
      final days = [
        today.plus(-1),
        today,
        today,
        today.plus(-1),
        today.plus(-2),
        today,
      ];
      expect(Progress.streak(days, today: today), 3);
    });

    test('a streak spanning a month boundary is unbroken', () {
      final nov1 = CalendarDay.ymd(2026, 11, 1);
      final days = [
        nov1,
        CalendarDay.ymd(2026, 10, 31),
        CalendarDay.ymd(2026, 10, 30),
      ];
      expect(Progress.streak(days, today: nov1), 3);
    });

    test('a future day in the data does not count toward the streak', () {
      // Clock skew, or a row synced from a device set to tomorrow. It must
      // not be able to extend a run.
      final days = [today.plus(1), today.plus(3)];
      expect(Progress.streak(days, today: today), 0);
    });
  });

  group('weekday derivation', () {
    test('ordinal % 7 == 0 really is a Monday', () {
      // The seven-day streak row labels each bar from `ordinal % 7`, which is
      // only correct if day number 0 falls on a Monday. That is a claim about
      // the Julian day numbering, not something visible in the widget: get it
      // wrong and every label is shifted, on every screen, forever, while the
      // bars stay right. Checked against DateTime, which knows.
      var checked = 0;
      for (var i = 0; i < 400; i++) {
        final date = DateTime(2026, 1, 1).add(Duration(days: i));
        final day = CalendarDay.of(date);
        // DateTime.monday == 1, so a Monday must land on ordinal % 7 == 0.
        expect(
          day.ordinal % 7,
          date.weekday - 1,
          reason: 'weekday of $date (${date.weekday})',
        );
        checked++;
      }
      expect(checked, 400);
    });
  });
}
