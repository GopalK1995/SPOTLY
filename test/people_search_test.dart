import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/friends/friend_providers.dart';
import 'package:spotly/features/friends/widgets/people_search.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/people_directory.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_people_directory.dart';

final _me = SpotlyUser(
  id: 'u-me',
  displayName: 'Krishna',
  createdAt: DateTime(2026, 9, 1),
);

SpotlyUser _person(String id, String name) =>
    SpotlyUser(id: id, displayName: name, createdAt: DateTime(2026, 9, 1));

late FakePeopleDirectory directory;
late List<String> added;

Widget _app({List<SpotlyUser> people = const []}) {
  directory = FakePeopleDirectory(people: people);
  added = [];
  return ProviderScope(
    overrides: [
      peopleDirectoryProvider.overrideWithValue(directory),
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(initialUser: _me),
      ),
    ],
    child: MaterialApp(
      home: Scaffold(body: PeopleSearch(onAdd: added.add)),
    ),
  );
}

/// Types [text] and lets the debounce fire.
Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('it asks for a name before it does anything', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.textContaining('at least 3 letters'), findsOneWidget);
  });

  testWidgets('a short query never reaches the network', (tester) async {
    // A one-letter search returns most of the user base, which turns "add a
    // friend" into "browse everyone who uses this app".
    await tester.pumpWidget(_app(people: [_person('u-1', 'Arun')]));
    await tester.pumpAndSettle();

    await _type(tester, 'Ar');

    expect(directory.queries, isEmpty);
    expect(find.text('Arun'), findsNothing);
  });

  testWidgets('a long enough query finds people', (tester) async {
    await tester.pumpWidget(
      _app(people: [_person('u-1', 'Arun'), _person('u-2', 'Priya')]),
    );
    await tester.pumpAndSettle();

    await _type(tester, 'Aru');

    expect(directory.queries, ['Aru']);
    expect(find.text('Arun'), findsOneWidget);
    expect(find.text('Priya'), findsNothing);
  });

  testWidgets('tapping add reports the person', (tester) async {
    await tester.pumpWidget(_app(people: [_person('u-1', 'Arun')]));
    await tester.pumpAndSettle();
    await _type(tester, 'Aru');

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(added, ['u-1']);
  });

  testWidgets('no match says nothing about whether the person exists', (
    tester,
  ) async {
    // A search that reports "no such user" is an account-enumeration tool.
    await tester.pumpWidget(_app(people: [_person('u-1', 'Arun')]));
    await tester.pumpAndSettle();

    await _type(tester, 'Zebediah');

    expect(find.text('Nobody found by that name.'), findsOneWidget);
  });

  testWidgets('clearing the field puts the hint back', (tester) async {
    await tester.pumpWidget(_app(people: [_person('u-1', 'Arun')]));
    await tester.pumpAndSettle();
    await _type(tester, 'Aru');
    expect(find.text('Arun'), findsOneWidget);

    await _type(tester, '');

    expect(find.text('Arun'), findsNothing);
    expect(find.textContaining('at least 3 letters'), findsOneWidget);
  });

  testWidgets('typing quickly searches once, not once per letter', (
    tester,
  ) async {
    // A request per keystroke would be a request per keystroke.
    await tester.pumpWidget(_app(people: [_person('u-1', 'Arun')]));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Aru');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(find.byType(TextField), 'Arun');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(find.byType(TextField), 'Arun ');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(directory.queries, hasLength(1));
    expect(directory.queries.single, 'Arun ');
  });

  test('the minimum is a real constant, not a magic number in a widget', () {
    expect(PeopleDirectory.minQueryLength, greaterThanOrEqualTo(3));
  });
}
