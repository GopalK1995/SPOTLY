import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/people_directory.dart';

/// Answers searches from a fixed list, and records what it was asked.
class FakePeopleDirectory implements PeopleDirectory {
  final List<SpotlyUser> people;

  /// Every query it received, so a test can prove a short one never went out.
  final queries = <String>[];

  FakePeopleDirectory({this.people = const []});

  @override
  Future<List<SpotlyUser>> search({
    required String query,
    required String excludingUserId,
  }) async {
    queries.add(query);
    if (query.trim().length < PeopleDirectory.minQueryLength) return const [];

    final q = query.trim().toLowerCase();
    return [
      for (final p in people)
        if (p.id != excludingUserId && p.displayName.toLowerCase().contains(q))
          p,
    ];
  }
}
