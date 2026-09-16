import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../shared/models/spotly_user.dart';
import '../../shared/repositories/people_directory.dart';
import '../../shared/sync_identity.dart';
import '../database/app_database.dart';

/// Searches the `users` table, and remembers whoever it finds.
///
/// Writing the results into the local database is the point, not a cache: the
/// friends list renders names from local rows, so a friendship added from a
/// search would otherwise point at a user this device has never heard of and
/// be dropped by `friendsOf` as a dangling row.
class SupabasePeopleDirectory implements PeopleDirectory {
  final SupabaseClient _client;
  final AppDatabase _db;

  const SupabasePeopleDirectory(this._client, this._db);

  /// A short cap. This is a picker, not a browser.
  static const _limit = 20;

  @override
  Future<List<SpotlyUser>> search({
    required String query,
    required String excludingUserId,
  }) async {
    final trimmed = query.trim();
    if (trimmed.length < PeopleDirectory.minQueryLength) return const [];
    if (_client.auth.currentUser == null) return const [];

    try {
      final rows =
          await _client
                  .from('users')
                  .select()
                  // `ilike` rather than `like`: nobody types their friend's
                  // capitalisation correctly, and a case-sensitive search
                  // fails in a way that looks like the person not existing.
                  .ilike('display_name', '%${_escape(trimmed)}%')
                  .neq('id', excludingUserId)
                  .limit(_limit)
              as List<dynamic>;

      final found = <SpotlyUser>[];
      for (final raw in rows) {
        final row = raw as Map<String, dynamic>;
        final id = row['id'] as String;

        // Nothing seeded can arrive from the server, but the guard is cheap
        // and this is the one place a stranger's id enters the app.
        if (SyncIdentity.isSeedUser(id)) continue;

        final user = SpotlyUser(
          id: id,
          displayName: row['display_name'] as String,
          photoUrl: row['profile_photo'] as String?,
          createdAt:
              DateTime.tryParse(row['created_at'] as String? ?? '')
                  ?.toLocal() ??
              DateTime.now(),
        );

        await _remember(user);
        found.add(user);
      }
      return found;
    } on Object catch (e) {
      // Never throws: this runs on a keystroke.
      debugPrint('People search failed: $e');
      return const [];
    }
  }

  /// Writes a found person into the local users table.
  ///
  /// Deliberately NOT queued for sync. This row came FROM the server; pushing
  /// it back would mean every device that searched for someone tried to
  /// rewrite that person's profile, which row-level security would reject
  /// anyway — one rejected row per search, forever, in everybody's outbox.
  Future<void> _remember(SpotlyUser user) async {
    await _db
        .into(_db.users)
        .insertOnConflictUpdate(
          UsersCompanion.insert(
            id: user.id,
            displayName: user.displayName,
            profilePhoto: Value(user.photoUrl),
            createdAt: user.createdAt,
          ),
        );
  }

  /// Escapes the wildcards a user can type into a `like` pattern.
  ///
  /// Without this, searching for "%" matches everyone — the exact browsing
  /// this class exists to prevent.
  static String _escape(String q) =>
      q.replaceAll('\\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');
}
