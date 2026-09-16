import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/friends/friend_providers.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/friends/friend_providers.dart';
import 'package:spotly/features/friends/friends_screen.dart';
import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/friend_repository.dart';

import 'fakes/fake_people_directory.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_friend_repository.dart';

SpotlyUser _user(String id, String name) =>
    SpotlyUser(id: id, displayName: name, createdAt: DateTime(2026, 8, 1));

final _me = _user('u-me', 'Krishna');

Friend _friend(String id, String name) =>
    Friend(id: 'f-$id', user: _user(id, name), since: DateTime(2026, 9, 1));

Widget _app(FriendRepository repo) => ProviderScope(
  overrides: [
    // The screen now offers a name search as the primary way to add someone.
    peopleDirectoryProvider.overrideWithValue(FakePeopleDirectory()),
    friendRepositoryProvider.overrideWithValue(repo),
    authRepositoryProvider.overrideWithValue(
      FakeAuthRepository(initialUser: _me),
    ),
  ],
  child: const MaterialApp(home: FriendsScreen()),
);

void main() {
  testWidgets('people you can add are listed with an Add action', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        FakeFriendRepository(
          addable: [
            _user('seed-u-arun', 'Arun'),
            _user('seed-u-priya', 'Priya'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Arun'), findsOneWidget);
    expect(find.text('Priya'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Add'), findsNWidgets(2));
  });

  testWidgets('friends and addable people are kept apart', (tester) async {
    await tester.pumpWidget(
      _app(
        FakeFriendRepository(
          friends: [_friend('seed-u-arun', 'Arun')],
          addable: [_user('seed-u-priya', 'Priya')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FRIENDS'), findsOneWidget);
    expect(find.text('ALSO ON THIS DEVICE'), findsOneWidget);

    // Arun is already a friend, so he has no Add button; Priya does.
    expect(find.widgetWithText(TextButton, 'Add'), findsOneWidget);
  });

  testWidgets('a section with nobody in it is omitted', (tester) async {
    // An empty "FRIENDS" heading over nothing is worse than no heading.
    await tester.pumpWidget(
      _app(FakeFriendRepository(addable: [_user('seed-u-arun', 'Arun')])),
    );
    await tester.pumpAndSettle();

    expect(find.text('FRIENDS'), findsNothing);
    expect(find.text('ALSO ON THIS DEVICE'), findsOneWidget);
  });

  testWidgets('tapping Add records the friendship', (tester) async {
    final repo = FakeFriendRepository(addable: [_user('seed-u-arun', 'Arun')]);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pumpAndSettle();

    expect(repo.added, [('u-me', 'seed-u-arun')]);
  });

  testWidgets('it explains what the seeded discoverers are', (tester) async {
    // The copy this replaces promised that adding real people was "coming
    // soon". It is here now, and a stale promise is worse than none: it tells
    // someone the feature they just used does not exist.
    await tester.pumpWidget(
      _app(FakeFriendRepository(addable: [_user('seed-u-arun', 'Arun')])),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('came with the app'), findsOneWidget);
    expect(
      find.textContaining('soon'),
      findsNothing,
      reason: 'the promise has been kept, so it must stop being made',
    );
    expect(find.textContaining('Phase'), findsNothing);
  });

  testWidgets('there is no activity feed', (tester) async {
    // §16: Spotly must not become a social feed. Asserted, so a later phase
    // has to argue with it deliberately rather than drift into one.
    await tester.pumpWidget(
      _app(FakeFriendRepository(friends: [_friend('seed-u-arun', 'Arun')])),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('ago'), findsNothing);
    expect(find.textContaining('spotted'), findsNothing);
  });

  testWidgets('a repository failure shows an error, not a blank tab', (
    tester,
  ) async {
    await tester.pumpWidget(_app(ThrowingFriendRepository()));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not load'), findsOneWidget);
  });
}
