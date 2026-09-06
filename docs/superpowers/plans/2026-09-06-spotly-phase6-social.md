# Spotly Phase 6 — Social Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Friends you can actually have, animals worth walking to, and a card worth sending — without a backend.

**Architecture:** `FriendRepository` owns both friends and the people you could add, since both come from the `users` table. A friendship's syncability is **derived** from its `friend_user_id`, never stored. The haversine moves out of `DriftAnimalRepository` into `shared/utils` so nearby and the map share one implementation. `share_plus` lives behind a `ShareService` interface in `core/`, like every other vendor package.

**Tech Stack:** Flutter · Drift 2.34.3 · Riverpod 3.4.2 · go_router 17.5.0 · geocoding 5.0.0 · **share_plus 13.3.0** (new, verified resolvable).

**Spec:** `docs/superpowers/specs/2026-09-06-spotly-phase6-social-design.md`

## Global Constraints

- **Rule 1 — Feature code must never import infrastructure or vendor packages.** Enforced by `test/architecture_test.dart`. This phase adds `share_plus` to the banned list.
- **Rule 2 — No mocking framework.** Hand-written fakes in `test/fakes/`.
- **The guard may only be strengthened.**
- **Keep `dependency_overrides: path_provider_android: 2.2.17`.**
- **Palette:** `AppColors` only. Never a literal `Color(0x...)`.
- **Nothing that leaves the device may contain a coordinate.** The share card carries the stored locality and nothing finer (§22).
- **§22's line is exact** wherever the app sends someone toward an animal: `Observe responsibly. Do not disturb animals.`
- **A friendship's syncability is derived, never stored.**
- Builds use `--dart-define-from-file=env.json`.

---

## What already exists (read before assuming)

| Thing | Status |
|---|---|
| `friends` table | `id, user_id, friend_user_id, status, created_at`. **`status` is NOT NULL and nothing has ever written it.** Zero rows |
| `users` table | 5 rows on a signed-in device: the real user plus four `seed-u-` discoverers. **No repository reads it** |
| `CollectionRepository.summary(String userId)` | Already scoped by user — needs no new method |
| `collectionSummaryProvider` | **Hardcodes `currentUser`.** This is the thing Phase 5's reuse note missed |
| `DiscoveriesScreen` | A `ConsumerWidget` with no parameters, reading that provider |
| `DriftAnimalRepository._metres` | A private static haversine. Nearby needs the same maths |
| `AnimalCardScreen` | No `AppBar` — a `_BackButton` is `Positioned` inside a `Stack` over `RarityHeader`. A Share action goes beside it |
| `AnimalProfile` | `animal, species, journey, discovererCount, observations, characteristics`, plus `sightingCount`, `firstSpotted`, `firstDiscoverer` |
| `Animal.discoveryPlace` | Added in Phase 5. `String?` — the locality the share card prints |
| Friend Finder badge | Hardcoded `(0, 10, locked)` in `DriftCollectionRepository.badges` |

### The trap this phase must not fall into

**A share card is the only thing Spotly makes that leaves the device.** Everything else stays
in a local database behind an app sandbox. `Animal` carries `approxLocation`, and a card that
prints it — or a widget tree that merely holds it in a `Text` — has exported a coordinate.

Task 5 asserts the negative directly: no coordinate in the text, and none in the rendered
widget tree.

---

## File Structure

| Path | Responsibility | Task |
|---|---|---|
| `lib/shared/models/friend.dart` | *create* — with the derived `syncable` | 1 |
| `lib/shared/repositories/friend_repository.dart` | *create* | 1 |
| `lib/core/database/drift_friend_repository.dart` | *create* | 1 |
| `test/fakes/fake_friend_repository.dart` | *create* | 1 |
| `lib/features/friends/friend_providers.dart` | *create* | 2 |
| `lib/features/friends/friends_screen.dart` | *modify* — replaces the placeholder | 2, 4 |
| `lib/features/friends/widgets/friend_row.dart` | *create* | 2 |
| `lib/features/discoveries/collection_providers.dart` | *modify* — family keyed by user | 3 |
| `lib/features/discoveries/discoveries_screen.dart` | *modify* — optional user id | 3 |
| `lib/navigation/app_router.dart` | *modify* — `/friends/:id` | 3 |
| `lib/shared/utils/distance_bucket.dart` | *create* — haversine **and** buckets | 4 |
| `lib/core/database/drift_animal_repository.dart` | *modify* — use the shared haversine | 4 |
| `lib/features/friends/widgets/nearby_prompt.dart` | *create* | 4 |
| `lib/shared/repositories/share_service.dart` | *create* — interface only | 5 |
| `lib/core/share/platform_share_service.dart` | *create* — `share_plus` lives here | 5 |
| `lib/features/animal/widgets/share_card.dart` | *create* — the rendered artwork | 5 |
| `lib/features/animal/animal_card_screen.dart` | *modify* — a Share action | 5 |
| `lib/core/database/drift_collection_repository.dart` | *modify* — Friend Finder | 4 |
| `test/architecture_test.dart` | *modify* — ban `share_plus` | 5 |

---

### Task 1: Friends, and the rule that keeps them off the server

**Files:**
- Create: `lib/shared/models/friend.dart`
- Create: `lib/shared/repositories/friend_repository.dart`
- Create: `lib/core/database/drift_friend_repository.dart`
- Create: `test/fakes/fake_friend_repository.dart`
- Create: `test/friends_test.dart`

**Interfaces:**
- Produces: `Friend({required String id, required SpotlyUser user, required DateTime since})` with `syncable => !user.id.startsWith(seedUserPrefix)` · `FriendRepository.friendsOf(userId)`, `.addable(userId)`, `.add(userId, friendUserId)`.

Both lists come from `users`, so one repository owns both. Two repositories reading one table
is how they end up disagreeing about who exists.

- [ ] **Step 1: Write the failing test**

Create `test/friends_test.dart`:

```dart
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_friend_repository.dart';
import 'package:spotly/core/database/seed_data.dart';

import 'support/collection_fixtures.dart';

void main() {
  test('everyone seeded is addable, and nobody is a friend yet', () async {
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);

    expect(await repo.friendsOf(me), isEmpty);

    final addable = await repo.addable(me);
    expect(addable, hasLength(4));
    expect(addable.every((u) => u.id.startsWith('seed-u-')), isTrue);

    await db.close();
  });

  test('I am not addable to myself', () async {
    final db = await seededDbWithMe();
    final addable = await DriftFriendRepository(db).addable(me);
    expect(addable.any((u) => u.id == me), isFalse);

    await db.close();
  });

  test('adding moves someone from addable to friends', () async {
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);

    await repo.add(me, 'seed-u-arun');

    final friends = await repo.friendsOf(me);
    expect(friends, hasLength(1));
    expect(friends.single.user.displayName, 'Arun');

    final addable = await repo.addable(me);
    expect(addable, hasLength(3));
    expect(addable.any((u) => u.id == 'seed-u-arun'), isFalse);

    await db.close();
  });

  test('adding twice does not duplicate the friendship', () async {
    // Two taps on a slow device, or a rebuild that re-fires the callback.
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);

    await repo.add(me, 'seed-u-arun');
    await repo.add(me, 'seed-u-arun');

    expect(await repo.friendsOf(me), hasLength(1));
    await db.close();
  });

  test('a friendship carries a status, because the column requires one', () async {
    // `friends.status` has been NOT NULL since Phase 0 and nothing has ever
    // written it. An insert with no status throws.
    final db = await seededDbWithMe();
    await DriftFriendRepository(db).add(me, 'seed-u-arun');

    final row = await db.select(db.friends).getSingle();
    expect(row.status, 'accepted');
    expect(row.userId, me);
    expect(row.friendUserId, 'seed-u-arun');

    await db.close();
  });

  test('another user friendships are not mine', () async {
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);

    await repo.add('seed-u-priya', 'seed-u-arun');

    expect(await repo.friendsOf(me), isEmpty);
    expect(await repo.friendsOf('seed-u-priya'), hasLength(1));

    await db.close();
  });

  test('a seeded friendship is not syncable, and nothing stores that', () async {
    // Definition of done item 12. Phase 8 must never upload four people who do
    // not exist, and the rule that stops it is derived from the row rather
    // than written beside it.
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);
    await repo.add(me, 'seed-u-arun');

    expect((await repo.friendsOf(me)).single.syncable, isFalse);

    // The table has no column that could disagree with that.
    final columns = (await db
            .customSelect("PRAGMA table_info('friends')")
            .get())
        .map((r) => r.data['name'] as String)
        .toSet();
    expect(columns, {'id', 'user_id', 'friend_user_id', 'status', 'created_at'});

    await db.close();
  });

  test('a friendship with a real person would be syncable', () async {
    // The other half of the rule: it must distinguish, not just always say no.
    final db = await seededDbWithMe();
    await db.into(db.users).insert(
          UsersCompanion.insert(
            id: 'sb-real-person',
            displayName: 'Someone Real',
            createdAt: DateTime(2026, 9, 1),
          ),
        );
    final repo = DriftFriendRepository(db);
    await repo.add(me, 'sb-real-person');

    expect((await repo.friendsOf(me)).single.syncable, isTrue);
    await db.close();
  });

  test('friends come back in a stable order', () async {
    // The tab must not reshuffle between reads.
    final db = await seededDbWithMe();
    final repo = DriftFriendRepository(db);
    await repo.add(me, 'seed-u-rahul');
    await repo.add(me, 'seed-u-arun');

    final first = (await repo.friendsOf(me)).map((f) => f.user.id).toList();
    final second = (await repo.friendsOf(me)).map((f) => f.user.id).toList();
    expect(first, second);

    await db.close();
  });
}
```

Add `import 'package:drift/drift.dart' show Value;` only if the analyzer asks — the
`UsersCompanion.insert` above uses no `Value`.

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/friends_test.dart`
Expected: FAIL — `drift_friend_repository.dart` does not exist.

- [ ] **Step 3: The model**

Create `lib/shared/models/friend.dart`:

```dart
import 'spotly_user.dart';

/// The prefix `seedIfEmpty` gives its invented discoverers.
///
/// Lives here rather than in the seed because it is now a *rule* — the thing
/// that decides whether a friendship may leave the device — and Phase 8 will
/// read it from the domain layer, not from a database seeder.
const seedUserPrefix = 'seed-u-';

/// Someone you have added.
///
/// Carries the whole [SpotlyUser] rather than an id, because every screen that
/// shows a friend shows their name, and re-resolving ids per row is how a list
/// ends up doing a query per item.
class Friend {
  final String id;
  final SpotlyUser user;
  final DateTime since;

  const Friend({required this.id, required this.user, required this.since});

  /// Whether Phase 8 may upload this friendship.
  ///
  /// **Derived, never stored.** Arun, Priya, Rahul and Meera do not exist, and
  /// a stored flag saying so is a second copy of a fact the row already carries
  /// — the shape of bug Phases 4 and 5 spent eleven tasks removing.
  bool get syncable => !user.id.startsWith(seedUserPrefix);
}
```

- [ ] **Step 4: The interface**

Create `lib/shared/repositories/friend_repository.dart`:

```dart
import '../models/friend.dart';
import '../models/spotly_user.dart';

/// Friends, and the people you could add.
///
/// One repository for both because both come from the `users` table. Two
/// repositories reading one table is how they end up disagreeing about who
/// exists.
abstract interface class FriendRepository {
  Future<List<Friend>> friendsOf(String userId);

  /// Everyone who is neither [userId] nor already their friend.
  Future<List<SpotlyUser>> addable(String userId);

  /// Records a friendship. Idempotent: adding twice leaves one row.
  Future<void> add(String userId, String friendUserId);
}
```

- [ ] **Step 5: The implementation**

Create `lib/core/database/drift_friend_repository.dart`:

```dart
import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/friend_repository.dart';

import 'app_database.dart';

class DriftFriendRepository implements FriendRepository {
  final AppDatabase _db;
  DriftFriendRepository(this._db);

  /// There is no request flow — nobody exists to accept one — so a friendship
  /// is written already accepted. The column has been NOT NULL since Phase 0
  /// and nothing had ever written it; `pending` stays available for the real
  /// implementation Phase 8 brings.
  static const _status = 'accepted';

  @override
  Future<List<Friend>> friendsOf(String userId) async {
    final rows =
        await (_db.select(_db.friends)
              ..where((f) => f.userId.equals(userId))
              ..orderBy([(f) => OrderingTerm.asc(f.createdAt)]))
            .get();

    final users = {
      for (final u in await _db.select(_db.users).get()) u.id: u,
    };

    final out = <Friend>[];
    for (final row in rows) {
      final u = users[row.friendUserId];
      // A friendship pointing at a user row that is gone is dropped rather
      // than rendered as a blank. It cannot happen today; it is one migration
      // away from being able to.
      if (u == null) continue;
      out.add(
        Friend(
          id: row.id,
          user: SpotlyUser(
            id: u.id,
            displayName: u.displayName,
            photoUrl: u.profilePhoto,
            createdAt: u.createdAt,
          ),
          since: row.createdAt,
        ),
      );
    }
    return out;
  }

  @override
  Future<List<SpotlyUser>> addable(String userId) async {
    final already = (await (_db.select(
      _db.friends,
    )..where((f) => f.userId.equals(userId))).get())
        .map((f) => f.friendUserId)
        .toSet();

    final rows = await (_db.select(_db.users)
          ..orderBy([(u) => OrderingTerm.asc(u.displayName)]))
        .get();

    return [
      for (final u in rows)
        if (u.id != userId && !already.contains(u.id))
          SpotlyUser(
            id: u.id,
            displayName: u.displayName,
            photoUrl: u.profilePhoto,
            createdAt: u.createdAt,
          ),
    ];
  }

  @override
  Future<void> add(String userId, String friendUserId) async {
    // A deterministic id, so adding twice collides rather than duplicating.
    // `insertOnConflictUpdate` rather than a read-then-write: two taps landing
    // in the same frame would both pass a existence check.
    await _db
        .into(_db.friends)
        .insertOnConflictUpdate(
          FriendsCompanion.insert(
            id: '$userId:$friendUserId',
            userId: userId,
            friendUserId: friendUserId,
            status: _status,
            createdAt: DateTime.now(),
          ),
        );
  }
}
```

Add `import 'package:drift/drift.dart';` for `OrderingTerm`.

**The deterministic id is the idempotency.** A `select`-then-`insert` looks equivalent and is
not: two taps in one frame both read "absent" and both insert. This is the same trap Phase 3's
double-publish guard and Phase 4's confirm guard were written for.

- [ ] **Step 6: The fake**

Create `test/fakes/fake_friend_repository.dart`:

```dart
import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/friend_repository.dart';

class FakeFriendRepository implements FriendRepository {
  final List<Friend> friends;
  final List<SpotlyUser> people;

  /// Records what was added so a test can assert on it.
  final added = <(String, String)>[];

  FakeFriendRepository({
    List<Friend>? friends,
    List<SpotlyUser>? addable,
  }) : friends = friends ?? [],
       people = addable ?? [];

  @override
  Future<List<Friend>> friendsOf(String userId) async => friends;

  @override
  Future<List<SpotlyUser>> addable(String userId) async => people;

  @override
  Future<void> add(String userId, String friendUserId) async =>
      added.add((userId, friendUserId));
}

class ThrowingFriendRepository implements FriendRepository {
  @override
  Future<List<Friend>> friendsOf(String userId) async =>
      throw Exception('no database');
  @override
  Future<List<SpotlyUser>> addable(String userId) async =>
      throw Exception('no database');
  @override
  Future<void> add(String userId, String friendUserId) async =>
      throw Exception('no database');
}
```

- [ ] **Step 7: Run the tests**

Run: `flutter test test/friends_test.dart`
Expected: all nine pass.

Run: `flutter test`
Expected: all green.

- [ ] **Step 8: Mutation-check the syncable rule**

Definition of done item 12 rests entirely on this.

Temporarily change `syncable` to `=> true`.

Run: `flutter test test/friends_test.dart`
Expected: **FAIL** on "a seeded friendship is not syncable".

Then change it to `=> false` and run again.
Expected: **FAIL** on "a friendship with a real person would be syncable".

Two mutations, because a rule that only ever says "no" passes the first test and is still
wrong. Restore and confirm green.

- [ ] **Step 9: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(social): friends, and a syncability rule that is derived"
```

---

### Task 2: The Friends tab

**Files:**
- Create: `lib/features/friends/friend_providers.dart`
- Modify: `lib/features/friends/friends_screen.dart`
- Create: `lib/features/friends/widgets/friend_row.dart`
- Modify: `lib/main.dart`
- Create: `test/friends_screen_test.dart`

**Interfaces:**
- Produces: `friendRepositoryProvider`, `friendsProvider`, `addableProvider`.
- Consumes: Task 1.

**§16's test applies to every element here:** *social features exist to encourage real-world
discovery.* A list you tap into passes. A chronological stream does not, and nothing in this
task may become one.

- [ ] **Step 1: Write the failing test**

Create `test/friends_screen_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/friends/friend_providers.dart';
import 'package:spotly/features/friends/friends_screen.dart';
import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/friend_repository.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_friend_repository.dart';

SpotlyUser _user(String id, String name) =>
    SpotlyUser(id: id, displayName: name, createdAt: DateTime(2026, 8, 1));

final _me = _user('u-me', 'Krishna');

Widget _app(FriendRepository repo) => ProviderScope(
  overrides: [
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
          addable: [_user('seed-u-arun', 'Arun'), _user('seed-u-priya', 'Priya')],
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
          friends: [
            Friend(
              id: 'f1',
              user: _user('seed-u-arun', 'Arun'),
              since: DateTime(2026, 9, 1),
            ),
          ],
          addable: [_user('seed-u-priya', 'Priya')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FRIENDS'), findsOneWidget);
    expect(find.text('PEOPLE YOU CAN ADD'), findsOneWidget);

    // Arun is a friend, so he has no Add button; Priya does.
    expect(find.widgetWithText(TextButton, 'Add'), findsOneWidget);
  });

  testWidgets('tapping Add records the friendship', (tester) async {
    final repo = FakeFriendRepository(
      addable: [_user('seed-u-arun', 'Arun')],
    );
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pumpAndSettle();

    expect(repo.added, [('u-me', 'seed-u-arun')]);
  });

  testWidgets('the screen says adding a real person is not possible yet', (
    tester,
  ) async {
    // The honest limit, stated once. Without it, four invented people read as
    // a bug rather than a placeholder.
    await tester.pumpWidget(
      _app(FakeFriendRepository(addable: [_user('seed-u-arun', 'Arun')])),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Phase'), findsNothing,
        reason: 'the user does not know what a phase is');
    expect(find.textContaining('soon'), findsOneWidget);
  });

  testWidgets('there is no activity feed', (tester) async {
    // §16: Spotly must not become a social feed. Asserted, so a later phase
    // has to argue with it deliberately rather than drift.
    await tester.pumpWidget(
      _app(
        FakeFriendRepository(
          friends: [
            Friend(
              id: 'f1',
              user: _user('seed-u-arun', 'Arun'),
              since: DateTime(2026, 9, 1),
            ),
          ],
        ),
      ),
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
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/friends_screen_test.dart`
Expected: FAIL — `friend_providers.dart` does not exist.

- [ ] **Step 3: The providers**

Create `lib/features/friends/friend_providers.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/friend.dart';
import '../../shared/models/spotly_user.dart';
import '../../shared/repositories/friend_repository.dart';
import '../auth/auth_providers.dart';

/// Overridden in `main()`. Interface only here — no vendor imports in feature
/// code.
final friendRepositoryProvider = Provider<FriendRepository>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

final friendsProvider = FutureProvider<List<Friend>>((ref) async {
  final user = ref.watch(authRepositoryProvider).currentUser;
  if (user == null) return const [];
  return ref.watch(friendRepositoryProvider).friendsOf(user.id);
});

final addableProvider = FutureProvider<List<SpotlyUser>>((ref) async {
  final user = ref.watch(authRepositoryProvider).currentUser;
  if (user == null) return const [];
  return ref.watch(friendRepositoryProvider).addable(user.id);
});
```

- [ ] **Step 4: The row**

Create `lib/features/friends/widgets/friend_row.dart`: an avatar circle with the person's
initial, their name, and either a trailing `TextButton('Add')` or a chevron. Use
`AppColors.primary` for the avatar tint. No dates, no counts, nothing that reads as activity.

- [ ] **Step 5: The screen**

Rewrite `friends_screen.dart` as a `ConsumerWidget` over both providers, with sections
`FRIENDS` and `PEOPLE YOU CAN ADD`, each omitted when empty. Adding calls the repository then
invalidates both providers, which is what moves someone between the lists without a restart.

The honest limit, once, beneath the addable list:

> Adding people you know is coming soon. For now, these are the discoverers whose animals are
> already on your map.

Note it avoids the word "Phase" — the reader is a user, not a contributor.

- [ ] **Step 6: Wire it in `main.dart`**

```dart
        friendRepositoryProvider.overrideWithValue(DriftFriendRepository(db)),
```

- [ ] **Step 7: Run the tests**

Run: `flutter test`
Expected: all green, including `architecture_test.dart`.

- [ ] **Step 8: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(social): the Friends tab -- people, not a feed"
```

---

### Task 3: A friend's field guide — the refactor Phase 5 underestimated

**Files:**
- Modify: `lib/features/discoveries/collection_providers.dart`
- Modify: `lib/features/discoveries/discoveries_screen.dart`
- Modify: `lib/features/friends/friends_screen.dart`
- Modify: `lib/navigation/app_router.dart`
- Modify: `test/discoveries_screen_test.dart`
- Create: `test/friend_guide_test.dart`

**Interfaces:**
- Changes: `collectionSummaryProvider` becomes `.family<CollectionSummary?, String>`; `badgesProvider` likewise; `DiscoveriesScreen({String? userId})`.

Phase 5's note said the repository was designed so this would need no second method. **True of
the repository, false of the provider** — and the provider is what the screen reads. Fix the
provider rather than adding a parallel screen.

- [ ] **Step 1: Write the failing test**

Create `test/friend_guide_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/discoveries/collection_providers.dart';
import 'package:spotly/features/discoveries/discoveries_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/earned_badge.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/collection_repository.dart';

import 'fakes/fake_animal_repository.dart';
import 'fakes/fake_auth_repository.dart';

Animal _animal(String id, String name) => Animal(
  id: id,
  name: name,
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: const GeoPoint(lat: 12.9, lng: 77.5),
  sightingCount: 0,
  lastSeenAt: DateTime(2026, 9, 1),
);

CollectionSummary _guide(List<Animal> animals) => CollectionSummary(
  shelves: animals.isEmpty
      ? const []
      : [Shelf(name: 'Dog', animals: animals)],
  speciesCollected: animals.isEmpty ? 0 : 1,
  speciesTotal: 17,
  rarity: {for (final t in RarityTier.values) t: 0},
  places: const [],
);

/// Answers differently per user, which is the whole point of the refactor.
class PerUserCollectionRepository implements CollectionRepository {
  final Map<String, CollectionSummary> guides;
  PerUserCollectionRepository(this.guides);

  @override
  Future<CollectionSummary> summary(String userId) async =>
      guides[userId] ?? _guide(const []);

  @override
  Future<List<EarnedBadge>> badges(String userId) async => const [];
}

Widget _app({String? viewing}) => ProviderScope(
  overrides: [
    collectionRepositoryProvider.overrideWithValue(
      PerUserCollectionRepository({
        'u-me': _guide([_animal('a-mine', 'Shadow')]),
        'seed-u-arun': _guide([_animal('a-theirs', 'Kiwi')]),
      }),
    ),
    animalRepositoryProvider.overrideWithValue(FakeAnimalRepository()),
    authRepositoryProvider.overrideWithValue(
      FakeAuthRepository(
        initialUser: SpotlyUser(
          id: 'u-me',
          displayName: 'Krishna',
          createdAt: DateTime(2026, 8, 1),
        ),
      ),
    ),
  ],
  child: MaterialApp(home: DiscoveriesScreen(userId: viewing)),
);

void main() {
  testWidgets('with no user id, the guide is mine', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Shadow'), findsOneWidget);
    expect(find.text('Kiwi'), findsNothing);
  });

  testWidgets('with a friend id, the guide is theirs', (tester) async {
    await tester.pumpWidget(_app(viewing: 'seed-u-arun'));
    await tester.pumpAndSettle();

    expect(find.text('Kiwi'), findsOneWidget);
    expect(
      find.text('Shadow'),
      findsNothing,
      reason: 'a friend guide must not show my animals',
    );
  });

  testWidgets("a friend's guide does not invite them to use my camera", (
    tester,
  ) async {
    // "Spot your first animal to start your field guide" is addressed to the
    // reader. On someone else's empty guide it is nonsense.
    await tester.pumpWidget(_app(viewing: 'seed-u-nobody'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Spot your first'), findsNothing);
    expect(find.textContaining('has not'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/friend_guide_test.dart`
Expected: FAIL — `DiscoveriesScreen` takes no `userId`.

- [ ] **Step 3: Make the providers per-user**

In `collection_providers.dart`:

```dart
/// A field guide, by user id.
///
/// A family rather than a plain provider since Phase 6: the Friends tab opens
/// a friend's guide, and each needs its own cache entry. Phase 5 wrote that
/// the *repository* was already scoped for this, which was true — but this
/// provider hardcoded the signed-in user, and the screen reads the provider.
final collectionSummaryProvider =
    FutureProvider.family<CollectionSummary?, String>((ref, userId) async {
  return ref.watch(collectionRepositoryProvider).summary(userId);
});

final badgesProvider = FutureProvider.family<List<EarnedBadge>, String>((
  ref,
  userId,
) async {
  return ref.watch(collectionRepositoryProvider).badges(userId);
});

/// The signed-in user's id, or null. Kept separate so the screen can default
/// to "me" without every consumer repeating the auth lookup.
final myUserIdProvider = Provider<String?>(
  (ref) => ref.watch(authRepositoryProvider).currentUser?.id,
);
```

The null-user case moves from the provider to the screen: a family cannot be watched without a
key, so the screen decides whether it has one.

- [ ] **Step 4: Give the screen an optional user**

```dart
class DiscoveriesScreen extends ConsumerWidget {
  /// Whose guide to show. Null means the signed-in user's own.
  final String? userId;

  const DiscoveriesScreen({super.key, this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewing = userId ?? ref.watch(myUserIdProvider);
    if (viewing == null) {
      return const Scaffold(
        body: _Message('Sign in to start your field guide.'),
      );
    }

    final summary = ref.watch(collectionSummaryProvider(viewing));
    final badges = ref.watch(badgesProvider(viewing));
    final species = ref.watch(speciesByIdProvider);
    final isMine = userId == null;

    return Scaffold(
      backgroundColor: AppColors.background,
      // A friend's guide is pushed, so it needs a way back and a name. Your
      // own is a tab, and a tab with a back button is a bug.
      appBar: isMine
          ? null
          : AppBar(
              backgroundColor: AppColors.background,
              elevation: 0,
              foregroundColor: AppColors.ink,
              title: Text(friendName ?? 'Field guide'),
            ),
      body: SafeArea(
        bottom: false,
        child: summary.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const _Message('Could not load this field guide.'),
          data: (s) => s == null
              ? const _Message('Could not load this field guide.')
              : _Guide(
                  summary: s,
                  species: species.value ?? const {},
                  badges: badges.value ?? const [],
                  isMine: isMine,
                ),
        ),
      ),
    );
  }
}
```

`friendName` is looked up from `friendsProvider` by id, falling back to "Field guide" — the
screen must not fail because a name has not loaded yet.

- [ ] **Step 5: The empty state has two voices**

```dart
class _EmptyGuide extends StatelessWidget {
  final bool isMine;
  const _EmptyGuide({required this.isMine});
```

Mine: *"Spot your first animal to start your field guide."*
Theirs: *"They have not added any discoveries yet."*

The existing copy is addressed to the reader, and on someone else's guide it invites them to
use a camera they do not have. A test asserts the second voice exists.

Badges belong to a person, so a friend's guide shows theirs — that is correct and needs no
change beyond the family key.

- [ ] **Step 6: The route and the way in**

In `app_router.dart`, beside `/animal/:id`:

```dart
      // Outside the shell, like the animal card: a friend's guide is a place
      // you go and come back from, not a fifth tab.
      GoRoute(
        path: '/friends/:id',
        builder: (_, state) =>
            DiscoveriesScreen(userId: state.pathParameters['id']!),
      ),
```

In `friends_screen.dart`, a friend row pushes `/friends/${friend.user.id}`.

A friend's guide needs a way back. `DiscoveriesScreen` currently has no app bar because it is
a tab; when `userId != null` it gains one carrying the friend's name.

- [ ] **Step 7: Fix the existing screen test**

`test/discoveries_screen_test.dart` overrides `collectionSummaryProvider`, which is now a
family. Update its overrides to `collectionRepositoryProvider` instead — the fake repository
already exists and is the better seam anyway.

- [ ] **Step 8: Run everything**

Run: `flutter test`
Expected: all green.

- [ ] **Step 9: Mutation-check the scoping**

Temporarily make the screen ignore its parameter: `final viewing = ref.watch(myUserIdProvider);`

Run: `flutter test test/friend_guide_test.dart`
Expected: **FAIL** on "with a friend id, the guide is theirs".

Restore and confirm green.

- [ ] **Step 10: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(social): open a friend's field guide, reusing Phase 5's screen"
```

---

### Task 4: Nearby, and one haversine

**Files:**
- Create: `lib/shared/utils/distance_bucket.dart`
- Modify: `lib/core/database/drift_animal_repository.dart`
- Create: `lib/features/friends/widgets/nearby_prompt.dart`
- Modify: `lib/features/friends/friends_screen.dart`
- Modify: `lib/core/database/drift_collection_repository.dart`
- Create: `test/distance_bucket_test.dart`
- Modify: `test/friends_screen_test.dart`
- Modify: `test/badges_test.dart`

**Interfaces:**
- Produces: `metresBetween(GeoPoint, GeoPoint)` · `DistanceBucket` with `label` · `bucketFor(double metres)`.
- Changes: Friend Finder stops being hardcoded locked.

- [ ] **Step 1: Write the failing test**

Create `test/distance_bucket_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/utils/distance_bucket.dart';

void main() {
  test('the haversine matches known distances', () async {
    // Bengaluru City Railway Station to Lalbagh, about 4.3 km.
    const a = GeoPoint(lat: 12.9784, lng: 77.5726);
    const b = GeoPoint(lat: 12.9507, lng: 77.5848);
    expect(metresBetween(a, b), closeTo(4300, 400));
  });

  test('zero distance is zero, not NaN', () async {
    const a = GeoPoint(lat: 12.9, lng: 77.5);
    expect(metresBetween(a, a), closeTo(0, 0.001));
  });

  test('buckets read as ranges, never as a measurement', () async {
    expect(bucketFor(120).label, 'Right nearby');
    expect(bucketFor(500).label, 'A few minutes away');
    expect(bucketFor(3000).label, 'Under 5 km');
    expect(bucketFor(20000), isNull, reason: 'too far to be worth a prompt');
  });

  test('no bucket label contains a number of metres', () async {
    // The point of bucketing: a count derived from a point deliberately moved
    // 150m claims a precision the app does not have.
    for (final m in [0.0, 50.0, 299.0, 301.0, 999.0, 1001.0, 4999.0]) {
      final label = bucketFor(m)!.label;
      expect(
        RegExp(r'\d+\s*m\b').hasMatch(label),
        isFalse,
        reason: '"$label" reads as a measurement',
      );
    }
  });

  test('a bucket is wider than the fuzzing that feeds it', () async {
    // approximate() moves a point ~150m. A bucket narrower than that could
    // report "Right nearby" for something that is not, purely from the fuzz.
    const fuzzMetres = 150.0;
    for (final b in DistanceBucket.values) {
      if (b.maxMetres == double.infinity) continue;
      expect(
        b.maxMetres - b.minMetres,
        greaterThan(fuzzMetres),
        reason: '${b.label} is narrower than the fuzzing',
      );
    }
  });

  test('the boundaries do not leave a gap', () async {
    // A distance that falls into no bucket would render nothing with no
    // explanation.
    for (final m in [0.0, 299.9, 300.0, 999.9, 1000.0, 4999.9]) {
      expect(bucketFor(m), isNotNull, reason: '$m fell through');
    }
  });
}
```

Add to `test/badges_test.dart`:

```dart
  test('Friend Finder counts confirmations on friends animals', () async {
    // Unlocked in Phase 6. Phase 5 shipped it hardcoded locked because friends
    // did not exist.
    final db = await seededDbWithMe();
    await DriftFriendRepository(db).add(me, 'seed-u-arun');

    // a1 belongs to a seeded discoverer; confirm it twice.
    for (final id in ['sig-f1', 'sig-f2']) {
      await _confirm(db, id);
    }

    final b = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((x) => x.id == 'b-friend-finder');
    expect(b.locked, isFalse);
    expect(b.progress, greaterThan(0));
    expect(b.target, 10);

    await db.close();
  });

  test('a confirmation on a stranger animal does not count', () async {
    final db = await seededDbWithMe();
    // No friendship at all.
    await _confirm(db, 'sig-x');

    final b = (await DriftCollectionRepository(
      db,
    ).badges(me)).firstWhere((x) => x.id == 'b-friend-finder');
    expect(b.progress, 0);

    await db.close();
  });
```

**`_confirm` gains an animal id parameter**, and the test befriends whoever owns the animal it
confirms rather than assuming:

```dart
Future<void> _confirm(AppDatabase db, String id, {String animalId = 'a1'}) async {
```

```dart
    final owner = (await (db.select(db.animals)
              ..where((a) => a.id.equals('a1')))
            .getSingle())
        .createdBy;
    await DriftFriendRepository(db).add(me, owner);
```

A test that depends on which of four users the seed happened to assign is a test that breaks
the next time the seed changes.

- [ ] **Step 2: Run them to verify they fail**

Run: `flutter test test/distance_bucket_test.dart test/badges_test.dart`
Expected: FAIL — `distance_bucket.dart` does not exist; Friend Finder is locked.

- [ ] **Step 3: One haversine, in shared**

Create `lib/shared/utils/distance_bucket.dart`:

```dart
import 'dart:math';

import '../models/geo_point.dart';

/// Great-circle distance in metres.
///
/// Moved here from `DriftAnimalRepository`, where it was private. The nearby
/// prompt needs the same maths, and two haversines is two things to get wrong.
double metresBetween(GeoPoint a, GeoPoint b) {
  const r = 6371000.0;
  final dLat = (b.lat - a.lat) * pi / 180, dLng = (b.lng - a.lng) * pi / 180;
  final h =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(a.lat * pi / 180) *
          cos(b.lat * pi / 180) *
          sin(dLng / 2) *
          sin(dLng / 2);
  return 2 * r * asin(sqrt(h));
}

/// How far away something is, in words.
///
/// Never a number. Every animal's stored position is deliberately moved ~150m
/// by `approximate()`, and §22 requires that; a metre count derived from it
/// claims a precision the app does not have, and sends someone to the wrong
/// railing to look for a bird.
///
/// Each band is wider than the fuzzing, so the label stays true whichever way
/// the point was moved.
enum DistanceBucket {
  rightNearby('Right nearby', 0, 300),
  aFewMinutes('A few minutes away', 300, 1000),
  underFiveKm('Under 5 km', 1000, 5000);

  const DistanceBucket(this.label, this.minMetres, this.maxMetres);

  final String label;
  final double minMetres;
  final double maxMetres;
}

/// The bucket for [metres], or null when it is too far to be worth a prompt.
DistanceBucket? bucketFor(double metres) {
  for (final b in DistanceBucket.values) {
    if (metres < b.maxMetres) return b;
  }
  return null;
}
```

`bucketFor` reads `< maxMetres` in declaration order, so the bands cannot leave a gap between
them — which is what the boundaries test asserts.

- [ ] **Step 4: Retire the private copy**

In `drift_animal_repository.dart`, delete `_metres` and call `metresBetween`. Drop the now
unused `dart:math` import if nothing else needs it.

Run: `flutter test`
Expected: still green. If `nearby()` breaks, the two implementations were not equivalent, which
is exactly the reason for having one.

- [ ] **Step 5: The nearby prompt**

Create `lib/features/friends/widgets/nearby_prompt.dart`. It takes the animals, the species
map, the centre, and shows at most three, closest first:

```dart
            // §22, verbatim. A feature whose entire purpose is sending someone
            // toward an animal is exactly where this belongs.
            Text(
              'Observe responsibly. Do not disturb animals.',
```

Each entry: the animal's name, "found by {friend}", the bucket label, and a **Find** button
pushing `/animal/${animal.id}`.

Never render a metre count, and never put `approxLocation` into a `Text`.

- [ ] **Step 6: A nearby provider**

The prompt needs friends' animals near me. Compose from what exists rather than adding a
repository method:

```dart
/// Friends' animals close enough to be worth walking to.
///
/// Composed from `nearbyAnimalsProvider` and `friendsProvider` rather than a
/// new repository method: both already exist, and a third query would be a
/// third thing to keep in step with the ownership rule.
final nearbyFriendAnimalsProvider =
    FutureProvider<List<({Animal animal, Friend friend, DistanceBucket bucket})>>(
        (ref) async {
  final friends = await ref.watch(friendsProvider.future);
  if (friends.isEmpty) return const [];

  final byId = {for (final f in friends) f.user.id: f};
  final animals = await ref.watch(nearbyAnimalsProvider.future);
  final centre = await ref.watch(mapCentreProvider.future);

  final out = <({Animal animal, Friend friend, DistanceBucket bucket})>[];
  for (final a in animals) {
    final friend = byId[a.createdBy];
    if (friend == null) continue;
    final bucket = bucketFor(metresBetween(centre, a.approxLocation));
    // Too far to be worth walking to. Omitted rather than shown without a
    // distance, which would read as an unanswered question.
    if (bucket == null) continue;
    out.add((animal: a, friend: friend, bucket: bucket));
  }

  out.sort(
    (x, y) => metresBetween(centre, x.animal.approxLocation)
        .compareTo(metresBetween(centre, y.animal.approxLocation)),
  );
  // Three at most: this is a prompt to go outside, not a list to browse (§16).
  return out.take(3).toList();
});
```

**`Animal` gains `createdBy`.** It does not carry it today, and the prompt needs to know whose
animal it is. Chosen over a fourth repository query path: the collection already filters by
this column in SQL, the animal card already names a discoverer, and one more field on a model
is smaller than another way to ask the database the same question.

```dart
  /// Who discovered this animal. Nullable so every existing construction site
  /// still compiles — the same treatment `discoveryPlace` got in Phase 5.
  final String? createdBy;
```

Map it through in `DriftAnimalRepository._toModel` and `DriftCollectionRepository._toModel`,
both as `createdBy: r.createdBy`.

- [ ] **Step 7: Unlock Friend Finder**

In `drift_collection_repository.dart`'s `badges`:

```dart
    // Phase 6: friends exist. Confirmations on *their* animals, which is the
    // first badge needing another person's data.
    final friendIds = (await DriftFriendRepository(_db).friendsOf(userId))
        .map((f) => f.user.id)
        .toSet();

    final friendAnimalIds = friendIds.isEmpty
        ? const <String>{}
        : (await (_db.select(_db.animals)
                  ..where((a) => a.createdBy.isIn(friendIds.toList())))
                .get())
              .map((a) => a.id)
              .toSet();

    final friendConfirmations = confirmations
        .where((s) => friendAnimalIds.contains(s.animalId))
        .length;
```

and `'b-friend-finder': (friendConfirmations, 10, false)`.

**Query the `friends` table directly rather than constructing a second repository:**

```dart
    final friendIds = (await (_db.select(_db.friends)
              ..where((f) => f.userId.equals(userId)))
            .get())
        .map((f) => f.friendUserId)
        .toSet();
```

`DriftCollectionRepository` already holds the `AppDatabase` and already reads four other
tables. Building a `DriftFriendRepository` inside it would add an object to run a query it can
write in three lines, and injecting one would ripple through `main.dart` and every test that
constructs the collection repository — for no difference in behaviour.

- [ ] **Step 8: Run everything**

Run: `flutter test`
Expected: all green.

- [ ] **Step 9: Mutation-check the bucketing**

Temporarily make `DistanceBucket.rightNearby`'s label `'${'120'} m away'`.

Run: `flutter test test/distance_bucket_test.dart`
Expected: **FAIL** on "no bucket label contains a number of metres".

Then narrow `rightNearby` to `0, 100`.
Expected: **FAIL** on "a bucket is wider than the fuzzing".

Restore and confirm green.

- [ ] **Step 10: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(social): nearby friends' animals, bucketed rather than measured"
```

---

### Task 5: The share card — the one thing that leaves the device

**Files:**
- Create: `lib/shared/repositories/share_service.dart`
- Create: `lib/core/share/platform_share_service.dart`
- Create: `lib/features/animal/widgets/share_card.dart`
- Modify: `lib/features/animal/animal_card_screen.dart`
- Modify: `lib/features/animal/animal_providers.dart`
- Modify: `lib/main.dart`
- Modify: `test/architecture_test.dart`
- Modify: `pubspec.yaml`
- Create: `test/share_test.dart`
- Create: `test/fakes/fake_share_service.dart`

**Interfaces:**
- Produces: `ShareService.share({required String text, String? imagePath})` · `shareTextFor(AnimalProfile)` · `ShareCard` widget.

**Definition of done item 10 governs this whole task.** Everything else in Spotly stays in a
local database behind an app sandbox. This is the only artefact that travels, and `Animal`
carries `approxLocation` — a card that prints it, or a widget tree that merely holds it in a
`Text`, has exported a coordinate.

- [ ] **Step 1: Write the failing test**

Create `test/share_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/animal/widgets/share_card.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/animal_profile.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/models/species.dart';

const _secretLat = 12.9716;
const _secretLng = 77.5946;

final _bruno = Animal(
  id: 'a1',
  name: 'Bruno',
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: const GeoPoint(lat: _secretLat, lng: _secretLng),
  sightingCount: 7,
  lastSeenAt: DateTime(2026, 8, 29),
  discoveryPlace: 'Bengaluru',
);

const _streetDog = Species(
  id: 's1',
  name: 'Street Dog',
  category: 'Mammal',
  rarity: RarityTier.common,
  icon: 'dog',
  groupName: 'Dog',
);

AnimalProfile _profile({String? place = 'Bengaluru', int journey = 7}) =>
    AnimalProfile(
      animal: place == _bruno.discoveryPlace
          ? _bruno
          : Animal(
              id: _bruno.id,
              name: _bruno.name,
              speciesId: _bruno.speciesId,
              photoUrl: _bruno.photoUrl,
              approxLocation: _bruno.approxLocation,
              sightingCount: _bruno.sightingCount,
              lastSeenAt: _bruno.lastSeenAt,
              discoveryPlace: place,
            ),
      species: _streetDog,
      journey: [
        for (var i = 0; i < journey; i++)
          JourneyEntry(
            sighting: Sighting(
              id: 's$i',
              animalId: 'a1',
              userId: 'u-a',
              location: const GeoPoint(lat: _secretLat, lng: _secretLng),
              health: HealthObservation.healthy,
              observedAt: DateTime(2026, 8, 23 + i),
            ),
            observerName: i == 0 ? 'Krishna' : 'Arun',
          ),
      ],
      discovererCount: 2,
      observations: {for (final o in HealthObservation.values) o: 0},
      characteristics: const [],
    );

void main() {
  test('the share text follows §23', () async {
    final text = shareTextFor(_profile());
    expect(text, contains('Bruno'));
    expect(text, contains('Discovered by Krishna'));
    expect(text, contains('Bengaluru'));
    expect(text, contains('7 sightings'));
    expect(text, contains('Discover life around you.'));
  });

  test('the share text contains no coordinate', () async {
    // Definition of done item 10. The only artefact that leaves the device.
    final text = shareTextFor(_profile());
    expect(text, isNot(contains('12.97')));
    expect(text, isNot(contains('77.59')));
    expect(
      RegExp(r'-?\d{1,3}\.\d{4,}').hasMatch(text),
      isFalse,
      reason: 'a decimal with four places is a coordinate',
    );
  });

  test('an animal with no place omits the line rather than printing empty', () async {
    // Captured offline. "📍 " with nothing after it looks broken.
    final text = shareTextFor(_profile(place: null));
    expect(text, contains('Bruno'));
    expect(text, isNot(contains('📍')));
  });

  test('one sighting is singular', () async {
    expect(shareTextFor(_profile(journey: 1)), contains('1 sighting'));
    expect(shareTextFor(_profile(journey: 1)), isNot(contains('1 sightings')));
  });

  testWidgets('the rendered card shows no coordinate anywhere', (tester) async {
    // Not just the text: a Text widget holding a latitude would be baked into
    // the PNG. Asserted against the whole tree.
    await tester.pumpWidget(
      MaterialApp(home: ShareCard(profile: _profile())),
    );
    await tester.pumpAndSettle();

    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join(' | ');

    expect(texts, contains('BRUNO'));
    expect(texts, contains('Bengaluru'));
    expect(
      RegExp(r'-?\d{1,3}\.\d{4,}').hasMatch(texts),
      isFalse,
      reason: 'a coordinate reached the rendered card: $texts',
    );
  });

  testWidgets('the card carries the Spotly mark and the tagline', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ShareCard(profile: _profile())),
    );
    await tester.pumpAndSettle();

    expect(find.text('SPOTLY'), findsOneWidget);
    expect(find.text('Discover life around you.'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/share_test.dart`
Expected: FAIL — `share_card.dart` does not exist.

- [ ] **Step 3: Add the dependency and the guard**

Run: `flutter pub add share_plus`
Expected: `share_plus 13.3.0`.

Add `'package:share_plus'` to the banned list in `test/architecture_test.dart`, beside
`geocoding`. Strengthening only.

- [ ] **Step 4: The text**

In `share_card.dart`, above the widget:

```dart
/// §23's card as plain text.
///
/// Sent alongside the image so a recipient with images off still gets
/// something, and used alone when the render fails.
///
/// **Contains no coordinate.** The locality — "Bengaluru" — is the finest
/// location Spotly will export, and it is already an approximation of an
/// approximation. §22 forbids anything that could identify where someone
/// lives, and this is the only artefact that leaves the device.
String shareTextFor(AnimalProfile profile) {
  final name = profile.animal.name;
  final discoverer = profile.firstDiscoverer;
  final place = profile.animal.discoveryPlace?.trim();
  final n = profile.sightingCount;

  return [
    'SPOTLY',
    name.toUpperCase(),
    if (discoverer != null) 'Discovered by $discoverer',
    // Omitted rather than printed empty: an animal captured offline has no
    // place, and a lone pin emoji looks like a bug.
    if (place != null && place.isNotEmpty) '📍 $place',
    '$n ${n == 1 ? 'sighting' : 'sightings'}',
    'Discover life around you.',
  ].join('\n');
}
```

- [ ] **Step 5: The card**

`ShareCard` renders §23's layout in the app's own palette and type: the animal's photo ringed
in its rarity colour, the name, the discoverer, the place, the count, the tagline.

**The photo, not §23's emoji.** `Species.icon` holds `'dog'` — a name, not an emoji. Inventing
a name-to-emoji map to satisfy a mockup would be a second source of truth for how a species
looks, and the photo is better on a share card anyway.

Fixed size, e.g. `SizedBox(width: 600, height: 800)`, since it is rendered offscreen and never
laid out by a real screen.

Never put `approxLocation` in this widget, in any form.

- [ ] **Step 6: The service**

Create `lib/shared/repositories/share_service.dart`:

```dart
/// Hands something to the platform share sheet.
abstract interface class ShareService {
  /// Shares [text], with [imagePath] attached when one was rendered.
  ///
  /// A null [imagePath] is the ordinary degraded case, not an error: offscreen
  /// rendering fails on some devices, and a share that degrades beats a share
  /// that throws.
  Future<void> share({required String text, String? imagePath});
}
```

Create `lib/core/share/platform_share_service.dart` wrapping `share_plus`. Check the 13.3.0 API
before writing it — `Share.share` was replaced by `SharePlus.instance.share(ShareParams(...))`
in recent majors, and Phase 5 already lost time assuming a package's shape from memory.

- [ ] **Step 7: Render and share**

In `animal_card_screen.dart`, a share action beside `_BackButton` (the card has no `AppBar`;
Phase 4 removed it so the back button could scroll away — put Share in the same `Stack`,
`Positioned` on the right).

The render:

```dart
  /// Draws [ShareCard] offscreen and writes a PNG.
  ///
  /// Returns null on any failure. A `RepaintBoundary` outside the widget tree
  /// needs its own pipeline owner and an explicit frame, and it does not work
  /// everywhere — which is why the caller shares text either way.
  Future<String?> _renderCard(AnimalProfile profile) async { ... }
```

Then:

```dart
      final path = await _renderCard(profile);
      await ref.read(shareServiceProvider).share(
            text: shareTextFor(profile),
            imagePath: path,
          );
```

Write the PNG into the temp directory, not the documents directory: it is a hand-off, not a
stored asset, and Phase 3's `FilePhotoStore` owns everything that is kept.

- [ ] **Step 8: The fake and a widget test**

`FakeShareService` records `(text, imagePath)`. Add to `test/share_test.dart`:

```dart
  testWidgets('a failed render still shares the text', (tester) async {
    // Definition of done item 9. The fallback is the contract, not a nicety.
    final share = FakeShareService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          shareServiceProvider.overrideWithValue(share),
          // Renders nothing, standing in for a device where an offscreen
          // RepaintBoundary does not work.
          shareCardRendererProvider.overrideWithValue((_) async => null),
          animalRepositoryProvider.overrideWithValue(repoWith(_profile())),
        ],
        child: const MaterialApp(home: AnimalCardScreen(animalId: 'a1')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.ios_share));
    await tester.pumpAndSettle();

    expect(share.calls.single.text, contains('BRUNO'));
    expect(share.calls.single.imagePath, isNull);
  });
```

**The renderer is injected**, as `shareCardRendererProvider` — a
`Future<String?> Function(AnimalProfile)` whose default is the real offscreen render. A test
that depends on a render *genuinely* failing passes for the wrong reason the next time Flutter
changes, and there is no reliable way to force that failure anyway.

- [ ] **Step 9: Run everything**

Run: `flutter test`
Expected: all green, including `architecture_test.dart` with `share_plus` banned under
features.

- [ ] **Step 10: Mutation-check the privacy rule**

Item 10 is the one that matters.

Temporarily add the coordinate to the text: `'📍 ${profile.animal.approxLocation.lat}'`.

Run: `flutter test test/share_test.dart`
Expected: **FAIL** on "the share text contains no coordinate".

Then put it in the widget instead: a `Text('${profile.animal.approxLocation.lat}')` in
`ShareCard`.
Expected: **FAIL** on "the rendered card shows no coordinate anywhere".

Two mutations, because the text and the image are two separate ways to leak the same thing.
Restore and confirm green.

- [ ] **Step 11: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(social): share card -- image plus text, and no coordinates"
```

---

### Task 6: Device verification

**Files:** none, unless it finds something. Phases 4 and 5 both found things a green suite did
not, so expect this to change code.

- [ ] **Step 1: Build and install**

```bash
flutter build apk --debug --dart-define-from-file=env.json
```

Install over the existing install. **Do not `pm clear`** — the device has a signed-in session
and two real discoveries from Phase 5's verification, which is a better starting state than an
empty one.

- [ ] **Step 2: The Friends tab**

Open it. Expect four people under "PEOPLE YOU CAN ADD", no friends, and one line saying adding
real people is coming.

- [ ] **Step 3: Add a friend**

Tap Add on Arun. He moves to FRIENDS **without a restart**.

```bash
adb shell am force-stop tech.spotly.spotly
```

```bash
adb exec-out run-as tech.spotly.spotly sqlite3 app_flutter/spotly.sqlite "select id, user_id, friend_user_id, status from friends;"
```

Expected: one row, status `accepted`, `friend_user_id` = `seed-u-arun`.

**Force-stop before reading** — Phase 5's record explains why: `run-as sqlite3` opens its own
connection and Drift's writes sit in the write-ahead log until checkpoint. Ten minutes were
lost to that once.

- [ ] **Step 4: A friend's guide**

Tap Arun. Expect **his** animals, not yours, and a way back. Confirm the count matches:

```bash
adb exec-out run-as tech.spotly.spotly sqlite3 app_flutter/spotly.sqlite "select count(*) from animals where created_by='seed-u-arun';"
```

- [ ] **Step 5: Nearby**

With a friend added, the nearby prompt should list one to three of Arun's animals with a
bucket label. Check:

- the label is words, never a number of metres
- **§22's line is present**, verbatim
- **Find** opens that animal's card

If nothing appears, check the radius: `nearbyAnimalsProvider` uses 50 km, and the seeded
animals are spread ±0.045° around Bengaluru, so several should be in the 5 km band. An empty
prompt with friends added is a bug, not a quiet state.

- [ ] **Step 6: Share**

Open any animal card, tap Share. Expect the platform sheet with an image **and** text.

Share to a local target — Files, or a notes app — and **look at the image**. Then read the
text. Neither may contain a coordinate. This is the one check that cannot be delegated to a
test: the assertion covers the widget tree, but only a human can confirm the *rendered* pixels
say what they should.

- [ ] **Step 7: Friend Finder**

Confirm one of Arun's animals ("I found …" → Yes → observation → Confirm). Then open
Discoveries and check Friend Finder now reads `1/10` rather than "Coming with Friends".

```bash
adb exec-out run-as tech.spotly.spotly sqlite3 app_flutter/spotly.sqlite "select badge_id, datetime(earned_at,'unixepoch') from user_badges;"
```

- [ ] **Step 8: The syncable rule, on the device**

```bash
adb exec-out run-as tech.spotly.spotly sqlite3 app_flutter/spotly.sqlite "select friend_user_id, friend_user_id like 'seed-u-%' as unsyncable from friends;"
```

Expected: `1`. Definition of done item 12, checked where Phase 8 will check it.

- [ ] **Step 9: Full check**

```bash
flutter analyze
```

```bash
flutter test
```

```bash
flutter build apk --debug --dart-define-from-file=env.json
```

- [ ] **Step 10: Record what was found**

Append a verification section to the spec: the friends row, the share artefact (say explicitly
that the rendered image was inspected by eye), the Friend Finder progress, and anything left
unproven.

Phases 4 and 5 both recorded gaps — a shimmer that never rendered, a neighbourhood name that
never resolved. Those entries are worth more than a clean sheet.

```bash
git add -A
git commit -m "docs(social): Phase 6 device verification record"
```

---

## Verification checklist

| # | Done when | Proved by |
|---|---|---|
| 1 | The tab lists four discoverers, added apart from addable | Task 2 test · Task 6 Step 2 |
| 2 | Adding writes one row, no restart | Task 1 + 2 tests · Task 6 Step 3 |
| 3 | A friend's guide shows their animals, not mine | Task 3 test + mutation · Task 6 Step 4 |
| 4 | It reuses Phase 5's screen | Task 3 — one screen, an optional id |
| 5 | Nearby is bucketed, never a metre count | Task 4 tests + mutation · Task 6 Step 5 |
| 6 | §22's line appears with it, verbatim | Task 4 · Task 6 Step 5 |
| 7 | Find opens that animal | Task 4 · Task 6 Step 5 |
| 8 | Share sends image **and** text | Task 5 · Task 6 Step 6 |
| 9 | A failed render still shares text | Task 5 test |
| 10 | **No share artefact contains a coordinate** | Task 5 two mutations · Task 6 Step 6, by eye |
| 11 | Friend Finder counts and can be earned | Task 4 tests · Task 6 Step 7 |
| 12 | **A seed friendship is derivably unsyncable** | Task 1 two mutations · Task 6 Step 8 |
| 13 | No `features/` file imports Drift, geocoding or share_plus | `architecture_test.dart` |
| 14 | analyze clean · tests green · APK builds | Task 6 Step 9 |

Items 10 and 12 are the ones that matter, and each gets **two** mutations rather than one — a
rule that only ever answers "no" passes a single test and is still wrong, and the text and the
image are two separate ways to leak the same coordinate.
