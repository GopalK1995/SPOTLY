import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/calendar_day.dart';
import '../../shared/models/progress_summary.dart';
import '../../shared/repositories/progress_repository.dart';

/// Overridden in `main()`. Interface only here, like every other repository
/// provider in the app.
final progressRepositoryProvider = Provider<ProgressRepository>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

/// The user's own calendar day, read once per build of whatever watches it.
///
/// A provider rather than a `CalendarDay.of(DateTime.now())` at each call
/// site, for two reasons. Tests can override it, so a streak test does not
/// have to wait for midnight. And every widget in one frame agrees on what
/// day it is, which matters at the boundary: the header saying the streak is
/// safe while the quest list has already rolled over is the kind of
/// disagreement nobody reproduces.
final todayProvider = Provider<CalendarDay>(
  (ref) => CalendarDay.of(DateTime.now()),
);

/// XP, level, seeds and streak for one user, live.
///
/// A family because the Friends tab shows somebody else's totals, the same
/// shape `collectionSummaryProvider` ended up needing.
final progressSummaryProvider = StreamProvider.family<ProgressSummary, String>(
  (ref, userId) => ref
      .watch(progressRepositoryProvider)
      .watchSummary(userId, today: ref.watch(todayProvider)),
);
