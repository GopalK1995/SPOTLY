/// A local calendar day, as an integer.
///
/// A streak is a fact about the user's calendar, not about instants. Doing the
/// arithmetic on [DateTime] is the trap: `difference(..).inDays` is wall-clock
/// arithmetic, so on the two days a year a zone shifts, two consecutive dates
/// are 23 or 25 hours apart and "yesterday" comes out as the same day or as
/// two days ago. The streak then either refuses to break or breaks a day
/// early, in one timezone, twice a year -- and no test running in UTC can see
/// it.
///
/// So days are reduced to a day number first, with pure integer arithmetic,
/// and every comparison happens there.
extension type const CalendarDay(int ordinal) implements Object {
  /// The local calendar day [t] falls on.
  ///
  /// Reads [DateTime.year], [DateTime.month] and [DateTime.day] -- which are
  /// already local and already calendar fields -- and never subtracts two
  /// DateTimes.
  factory CalendarDay.of(DateTime t) => CalendarDay.ymd(t.year, t.month, t.day);

  /// The day number for a year, month and day.
  ///
  /// This is the standard proleptic-Gregorian day count (the same arithmetic
  /// behind a Julian day number), chosen because it is exact for every date
  /// without a table and without leap-year special cases at the call site.
  factory CalendarDay.ymd(int year, int month, int day) {
    // Shift the year to start in March, which puts the leap day last and
    // makes the month-length pattern regular enough to express in one term.
    final a = (14 - month) ~/ 12;
    final y = year + 4800 - a;
    final m = month + 12 * a - 3;
    return CalendarDay(
      day +
          (153 * m + 2) ~/ 5 +
          365 * y +
          y ~/ 4 -
          y ~/ 100 +
          y ~/ 400 -
          32045,
    );
  }

  /// The day [n] days after this one. Negative [n] goes back.
  CalendarDay plus(int n) => CalendarDay(ordinal + n);

  /// How many days [other] is after this one.
  int daysUntil(CalendarDay other) => other.ordinal - ordinal;

  /// `YYYY-MM-DD`, which is how a day is stored and sorted.
  ///
  /// Text rather than an integer in the database so a human reading a row can
  /// tell what it means, and so ordering by it is ordering by date.
  String get iso {
    // The inverse of the construction above.
    var a = ordinal + 32044;
    final b = (4 * a + 3) ~/ 146097;
    a -= 146097 * b ~/ 4;
    final c = (4 * a + 3) ~/ 1461;
    a -= 1461 * c ~/ 4;
    final e = (5 * a + 2) ~/ 153;

    final day = a - (153 * e + 2) ~/ 5 + 1;
    final month = e + 3 - 12 * (e ~/ 10);
    final year = 100 * b + c - 4800 + e ~/ 10;

    final mm = month.toString().padLeft(2, '0');
    final dd = day.toString().padLeft(2, '0');
    return '$year-$mm-$dd';
  }

  /// Parses a day written by [iso].
  ///
  /// Returns null rather than throwing: this reads rows, and one unreadable
  /// row must not take down the streak for every other day.
  static CalendarDay? tryParse(String s) {
    final parts = s.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return CalendarDay.ymd(y, m, d);
  }
}
