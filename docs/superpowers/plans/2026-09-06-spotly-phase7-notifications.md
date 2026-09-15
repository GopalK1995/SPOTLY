# Spotly Phase 7 — Notifications Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tell you about your own achievements and about a friend's animal you are standing near — and nothing else, and only if you asked.

**Architecture:** Three interfaces in `shared/` — notifications, preferences, geofences — with implementations in `core/`, so `lib/features/` never imports either new package. Preferences follow `OnboardingStateRepository` exactly: `shared_preferences`, not Drift, because Phase 8's sync iterates `sync_state` and a device-local switch has no business there. Badge unlocks are detected where badges are already evaluated, and **scoped to the signed-in user**.

**Tech Stack:** Flutter · Drift 2.34.3 · Riverpod 3.4.2 · go_router 17.5.0 · **flutter_local_notifications 22.3.0** · **native_geofence 1.3.1** (both new, both verified resolvable).

**Spec:** `docs/superpowers/specs/2026-09-06-spotly-phase7-notifications-design.md`

## Global Constraints

- **Rule 1 — Feature code must never import infrastructure or vendor packages.** Enforced by `test/architecture_test.dart`. This phase adds both new packages to the banned list.
- **Rule 2 — No mocking framework.** Hand-written fakes in `test/fakes/`.
- **The guard may only be strengthened.**
- **Keep `dependency_overrides: path_provider_android: 2.2.17`.**
- **Palette:** `AppColors` only. Never a literal `Color(0x...)`.
- **A notification never carries a coordinate or a distance.** Positions are fuzzed ~150m; a notification is not where the app starts claiming precision.
- **§22's line is exact** wherever the app sends someone toward an animal: `Observe responsibly. Do not disturb animals.`
- **No geofence exists while the switch is off.**
- **A notification is only ever about the signed-in user's own achievement.**
- Builds need `PUB_CACHE=C:\Users\Admin\dev-sdks\pub-cache` on this machine — the default cache is container-redirected and the Gradle daemon cannot copy through it. See the Phase 6 verification record.

---

## What already exists (read before assuming)

| Thing | Status |
|---|---|
| `user_badges` | Holds `<userId>:<badgeId>` rows. **Already contains two of Arun's**, written when Phase 6 opened his guide |
| `DriftCollectionRepository.badges(userId)` | Evaluates and stamps `earnedAt` on first unlock. The hook this phase needs |
| `OnboardingStateRepository` | `isComplete()` / `markComplete()`, backed by `PrefsOnboardingState(SharedPreferences)`. **The pattern to mirror** |
| `main()` | Already resolves `SharedPreferences` once and injects it |
| `DiscoveriesScreen` | Renders `BadgeWall(badges: badges)` after the shelves, for whichever user it is showing |
| `ProfileScreen` | A Phase 0 `EmptyState` placeholder at `/profile`, inside the shell |
| `CollectionStats` | `discovered, speciesCollected, speciesTotal, areas` |
| `BadgeWall` | `badges` |
| `AuthRepository.signOut()` | **Declared in Phase 1, called by nothing** |
| `friendsProvider` | The signed-in user's friends |
| `Animal.createdBy` | Added in Phase 6 — how a friend's animal is identified |

### The trap this phase exists to avoid

```
open a friend's guide
  → badges(seed-u-arun) evaluates
  → Arun crosses a threshold
  → a row is written                    correct, Phase 5's design
  → "You earned First Spot!"            WRONG — it is Arun's
```

Task 2 scopes the notification to the signed-in user. It is one condition and two tests, and
without it the feature is wrong the first time anyone taps a friend.

---

## File Structure

| Path | Responsibility | Task |
|---|---|---|
| `lib/shared/models/spotly_notification.dart` | *create* — what gets shown, as pure Dart | 1 |
| `lib/shared/repositories/notification_service.dart` | *create* — interface | 1 |
| `lib/shared/repositories/notification_prefs.dart` | *create* — interface | 1 |
| `lib/shared/repositories/geofence_service.dart` | *create* — interface | 1 |
| `lib/core/notifications/local_notification_service.dart` | *create* | 1 |
| `lib/core/notifications/prefs_notification_prefs.dart` | *create* | 1 |
| `lib/core/notifications/native_geofence_service.dart` | *create* | 3 |
| `test/fakes/fake_notification_service.dart` | *create* | 1 |
| `test/fakes/fake_notification_prefs.dart` | *create* | 1 |
| `test/fakes/fake_geofence_service.dart` | *create* | 3 |
| `lib/features/notifications/notification_providers.dart` | *create* | 1, 3 |
| `lib/features/animal/animal_card_screen.dart` | *modify* — notify on unlock | 2 |
| `lib/features/discoveries/discoveries_screen.dart` | *modify* — wall leaves your own tab | 4 |
| `lib/features/profile/profile_screen.dart` | *modify* — replaces the placeholder | 4 |
| `lib/features/profile/privacy_screen.dart` | *create* | 4 |
| `lib/features/notifications/notification_settings_screen.dart` | *create* | 5 |
| `lib/navigation/app_router.dart` | *modify* — settings, privacy | 4, 5 |
| `test/architecture_test.dart` | *modify* — ban both packages | 1 |

---

### Task 1: Three interfaces, and preferences that are not in the database

**Files:**
- Create: `lib/shared/models/spotly_notification.dart`
- Create: `lib/shared/repositories/notification_service.dart`
- Create: `lib/shared/repositories/notification_prefs.dart`
- Create: `lib/shared/repositories/geofence_service.dart`
- Create: `lib/core/notifications/local_notification_service.dart`
- Create: `lib/core/notifications/prefs_notification_prefs.dart`
- Create: `test/fakes/fake_notification_service.dart`
- Create: `test/fakes/fake_notification_prefs.dart`
- Create: `lib/features/notifications/notification_providers.dart`
- Modify: `lib/main.dart`, `test/architecture_test.dart`, `pubspec.yaml`
- Create: `test/notification_prefs_test.dart`

**Interfaces:**
- Produces: `SpotlyNotification({required String id, required String title, required String body, String? route})` · `NotificationService.show(SpotlyNotification)` / `.ensurePermission()` · `NotificationPrefs` with a getter and setter per channel · `GeofenceService`.

- [ ] **Step 1: Write the failing test**

Create `test/notification_prefs_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotly/core/notifications/prefs_notification_prefs.dart';
import 'package:spotly/shared/repositories/notification_prefs.dart';

Future<NotificationPrefs> _prefs([Map<String, Object> initial = const {}]) async {
  SharedPreferences.setMockInitialValues(initial);
  return PrefsNotificationPrefs(await SharedPreferences.getInstance());
}

void main() {
  test('milestones are on by default, nearby is off', () async {
    // Nearby costs a background-location permission, so it is opt-in (§22).
    // Milestones cost nothing and fire rarely.
    final prefs = await _prefs();
    expect(await prefs.isEnabled(NotificationChannel.milestones), isTrue);
    expect(await prefs.isEnabled(NotificationChannel.nearby), isFalse);
  });

  test('the two that need sync are off and stay off', () async {
    final prefs = await _prefs();
    expect(await prefs.isEnabled(NotificationChannel.friendDiscovery), isFalse);
    expect(await prefs.isEnabled(NotificationChannel.confirmation), isFalse);
  });

  test('a setting survives being read back', () async {
    final prefs = await _prefs();
    await prefs.setEnabled(NotificationChannel.nearby, true);
    expect(await prefs.isEnabled(NotificationChannel.nearby), isTrue);
  });

  test('a stored value beats the default', () async {
    // Definition of done item 7: a preference survives a restart, which for
    // shared_preferences means it is read back rather than re-defaulted.
    final prefs = await _prefs({'notify_milestones': false});
    expect(await prefs.isEnabled(NotificationChannel.milestones), isFalse);
  });

  test('every channel has a distinct key', () async {
    // Two channels sharing a key would make one switch move the other, which
    // is the kind of bug that looks like a UI glitch for weeks.
    final keys = NotificationChannel.values.map((c) => c.prefsKey).toSet();
    expect(keys, hasLength(NotificationChannel.values.length));
  });
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/notification_prefs_test.dart`
Expected: FAIL — neither file exists.

- [ ] **Step 3: Add both dependencies and strengthen the guard**

Run: `flutter pub add flutter_local_notifications native_geofence`
Expected: `flutter_local_notifications 22.3.0`, `native_geofence 1.3.1`.

In `test/architecture_test.dart`, add to the banned list beside `share_plus`:

```dart
      // Phase 7: notifications and geofences live behind interfaces in core/.
      'package:flutter_local_notifications',
      'package:native_geofence',
```

- [ ] **Step 4: The model and the channels**

Create `lib/shared/models/spotly_notification.dart`:

```dart
/// One thing worth interrupting someone for.
///
/// Pure Dart, so feature code and tests can build one without the plugin.
///
/// **Carries no coordinate and no distance.** Positions are fuzzed ~150m
/// (§22), and a notification is not where the app starts claiming precision
/// it does not have — the same rule Phase 6's share card and nearby prompt
/// follow.
class SpotlyNotification {
  /// Stable per subject, so re-showing replaces rather than stacks: unlocking
  /// the same badge twice must not leave two notifications.
  final String id;

  final String title;
  final String body;

  /// Where tapping it goes, e.g. `/animal/a12`. Null means "just open".
  final String? route;

  const SpotlyNotification({
    required this.id,
    required this.title,
    required this.body,
    this.route,
  });
}
```

Create `lib/shared/repositories/notification_prefs.dart`:

```dart
/// The four notifications §21 asks for.
enum NotificationChannel {
  milestones('notify_milestones', true),
  nearby('notify_nearby', false),
  // Both need another person's data, which arrives with sync in Phase 8.
  // Present rather than absent so the settings screen can say what they wait
  // for — a feature that appears from nowhere two phases later is more
  // confusing than one that explains itself.
  friendDiscovery('notify_friend_discovery', false),
  confirmation('notify_confirmation', false);

  const NotificationChannel(this.prefsKey, this.defaultOn);

  final String prefsKey;
  final bool defaultOn;

  /// Whether this channel can fire at all yet.
  bool get available =>
      this == NotificationChannel.milestones ||
      this == NotificationChannel.nearby;
}

/// Which notifications the user wants.
///
/// Deliberately NOT stored in Drift, for the reason Phase 1 wrote down about
/// the onboarding flag: this is device-local state that will never sync, and
/// Phase 8's sync loop iterates `sync_state` to decide what to push. A row in
/// there would be a trap.
abstract interface class NotificationPrefs {
  Future<bool> isEnabled(NotificationChannel channel);
  Future<void> setEnabled(NotificationChannel channel, bool value);
}
```

Create `lib/core/notifications/prefs_notification_prefs.dart`, mirroring
`PrefsOnboardingState` — takes an already-resolved `SharedPreferences` so `main()` loads it once
and tests can inject initial values:

```dart
class PrefsNotificationPrefs implements NotificationPrefs {
  final SharedPreferences _prefs;
  const PrefsNotificationPrefs(this._prefs);

  @override
  Future<bool> isEnabled(NotificationChannel channel) async =>
      _prefs.getBool(channel.prefsKey) ?? channel.defaultOn;

  @override
  Future<void> setEnabled(NotificationChannel channel, bool value) async =>
      _prefs.setBool(channel.prefsKey, value);
}
```

- [ ] **Step 5: The notification interface and its implementation**

Create `lib/shared/repositories/notification_service.dart`:

```dart
import '../models/spotly_notification.dart';

abstract interface class NotificationService {
  /// Asks for permission to post notifications, returning whether it was
  /// granted. Android 13+ requires this; earlier versions grant it implicitly.
  Future<bool> ensurePermission();

  /// Posts [notification], replacing any earlier one with the same id.
  ///
  /// **Never throws.** A notification that fails is not worth failing the
  /// action that produced it — the same contract Phase 5's place lookup and
  /// Phase 6's share render carry.
  Future<void> show(SpotlyNotification notification);
}
```

Create `lib/core/notifications/local_notification_service.dart` wrapping
`flutter_local_notifications`. **Read the installed package's API before writing this** —
Phase 5 lost time assuming `geocoding`'s shape and Phase 6 checked `share_plus` first and lost
none. Expect an `AndroidInitializationSettings`, an `initialize` call taking a tap callback, and
a channel that must be created before the first post.

The tap callback routes via the app's router; keep the router reference out of `core/` by having
the service take a `void Function(String route)` at construction.

- [ ] **Step 6: The geofence interface**

Create `lib/shared/repositories/geofence_service.dart`:

```dart
import '../models/geo_point.dart';

/// One place worth waking the app for.
class GeofenceRequest {
  final String id;
  final GeoPoint centre;
  final double radiusMetres;

  const GeofenceRequest({
    required this.id,
    required this.centre,
    required this.radiusMetres,
  });
}

/// Hands a set of places to the operating system to watch.
///
/// The OS does the monitoring; nothing of ours runs until a boundary is
/// crossed. Chosen over a polling foreground service, which would mean a
/// permanent notification — and §21's line is "do not over-notify".
abstract interface class GeofenceService {
  /// Whether background location has been granted.
  Future<bool> hasPermission();

  /// Asks for background location, returning whether it was granted.
  Future<bool> requestPermission();

  /// Replaces every registered fence with [requests].
  ///
  /// Replace rather than add: the set is derived from your friends and your
  /// sightings, and both change. Adding would leak fences for animals you have
  /// already confirmed.
  Future<void> replaceAll(List<GeofenceRequest> requests);

  /// Removes every fence. Called when the switch goes off.
  Future<void> clear();
}
```

The `native_geofence` implementation is Task 3; the interface lands now so Tasks 2 and 5 can
depend on it.

- [ ] **Step 7: The fakes**

`FakeNotificationService` records `shown`, and takes `granted` so a test can refuse permission.
`FakeNotificationPrefs` holds a `Map<NotificationChannel, bool>` seeded from the defaults.

- [ ] **Step 8: The providers, and `main()`**

Create `lib/features/notifications/notification_providers.dart` with a provider per interface,
each throwing `UnimplementedError('overridden in main()')`.

In `main()`, `prefs` is already resolved — reuse it:

```dart
        notificationPrefsProvider.overrideWithValue(
          PrefsNotificationPrefs(prefs),
        ),
```

- [ ] **Step 9: Run the tests**

Run: `flutter test`
Expected: all green, including `architecture_test.dart` with both packages banned.

- [ ] **Step 10: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(notify): interfaces, preferences and the two new dependencies"
```

---

### Task 2: Milestones, and the friend's-guide trap

**Files:**
- Modify: `lib/features/animal/animal_card_screen.dart`
- Modify: `lib/features/discoveries/collection_providers.dart`
- Create: `lib/features/notifications/milestone_watcher.dart`
- Create: `test/milestone_notification_test.dart`

**Interfaces:**
- Produces: a watcher that turns "a badge just became earned, for me" into one notification.

**This is the task the phase exists for.** §0 found real rows proving the trap is not
hypothetical.

- [ ] **Step 1: Write the failing test**

Create `test/milestone_notification_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/notifications/milestone_watcher.dart';
import 'package:spotly/shared/models/earned_badge.dart';

import 'fakes/fake_notification_prefs.dart';
import 'fakes/fake_notification_service.dart';

EarnedBadge _badge({
  String id = 'b-first-spot',
  String name = 'First Spot',
  int progress = 1,
  int target = 1,
  DateTime? earnedAt,
}) => EarnedBadge(
  id: id,
  name: name,
  description: 'Your first discovery.',
  icon: 'star',
  progress: progress,
  target: target,
  locked: false,
  earnedAt: earnedAt,
);

void main() {
  test('a newly earned badge notifies me', () async {
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );

    // Seed, then earn. The first call is always silent.
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 0)],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 1, earnedAt: DateTime(2026, 9, 6))],
    );

    expect(notifier.shown, hasLength(1));
    expect(notifier.shown.single.title, contains('First Spot'));
  });

  test("a friend's badge notifies nobody", () async {
    // §0's finding, in a test. Opening Arun's guide evaluates and stamps his
    // badges -- correct -- and must say nothing to me.
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );

    await watcher.check(
      userId: 'seed-u-arun',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 0)],
    );
    await watcher.check(
      userId: 'seed-u-arun',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 1, earnedAt: DateTime(2026, 9, 6))],
    );

    expect(notifier.shown, isEmpty);
  });

  test('a badge that was already earned notifies nothing', () async {
    // Otherwise every read of the collection re-announces everything.
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );

    final earned = _badge(progress: 1, earnedAt: DateTime(2026, 9, 1));
    await watcher.check(userId: 'u-me', signedInUserId: 'u-me', badges: [earned]);
    await watcher.check(userId: 'u-me', signedInUserId: 'u-me', badges: [earned]);

    expect(notifier.shown, isEmpty);
  });

  test('the first look is silent, however much is already earned', () async {
    // Opening the app must not announce a badge you earned last week.
    final notifier = FakeNotificationService();

    await MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    ).check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 1, earnedAt: DateTime(2026, 9, 1))],
    );

    expect(notifier.shown, isEmpty);
  });

  test('progress toward a badge notifies nothing', () async {
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );

    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(id: 'b-collector', progress: 3, target: 25)],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(id: 'b-collector', progress: 4, target: 25)],
    );

    expect(notifier.shown, isEmpty);
  });

  test('two badges at once are two notifications', () async {
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );

    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [
        _badge(id: 'b-first-spot', progress: 0),
        _badge(id: 'b-rare-find', name: 'Rare Find', progress: 0),
      ],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [
        _badge(id: 'b-first-spot', progress: 1, earnedAt: DateTime(2026, 9, 6)),
        _badge(
          id: 'b-rare-find',
          name: 'Rare Find',
          progress: 1,
          earnedAt: DateTime(2026, 9, 6),
        ),
      ],
    );

    expect(notifier.shown, hasLength(2));
    expect(
      notifier.shown.map((n) => n.id).toSet(),
      hasLength(2),
      reason: 'distinct ids, or the second replaces the first',
    );
  });

  test('nothing fires when the milestone switch is off', () async {
    final notifier = FakeNotificationService();
    final prefs = FakeNotificationPrefs()
      ..values[NotificationChannel.milestones] = false;

    final watcher = MilestoneWatcher(notifications: notifier, prefs: prefs);
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 0)],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 1, earnedAt: DateTime(2026, 9, 6))],
    );

    expect(notifier.shown, isEmpty);
  });

  test('the notification carries no coordinate', () async {
    final notifier = FakeNotificationService();
    final watcher = MilestoneWatcher(
      notifications: notifier,
      prefs: FakeNotificationPrefs(),
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 0)],
    );
    await watcher.check(
      userId: 'u-me',
      signedInUserId: 'u-me',
      badges: [_badge(progress: 1, earnedAt: DateTime(2026, 9, 6))],
    );

    final text = '${notifier.shown.single.title} ${notifier.shown.single.body}';
    expect(RegExp(r'-?\d{1,3}\.\d{4,}').hasMatch(text), isFalse);
  });
}
```

Add `import 'package:spotly/shared/repositories/notification_prefs.dart';` for the channel enum.

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/milestone_notification_test.dart`
Expected: FAIL — `milestone_watcher.dart` does not exist.

- [ ] **Step 3: The watcher**

Create `lib/features/notifications/milestone_watcher.dart`:

```dart
import '../../shared/models/earned_badge.dart';
import '../../shared/models/spotly_notification.dart';
import '../../shared/repositories/notification_prefs.dart';
import '../../shared/repositories/notification_service.dart';

/// Turns "a badge just became earned" into one notification.
///
/// Takes both lists rather than reading a repository, so the rule is testable
/// without a database and the caller decides when a comparison is meaningful.
class MilestoneWatcher {
  final NotificationService notifications;
  final NotificationPrefs prefs;

  const MilestoneWatcher({required this.notifications, required this.prefs});

  /// What was already earned, per user, since this app launch.
  ///
  /// The watcher remembers rather than the caller passing a `before` list.
  /// Reading a `FutureProvider`'s previous value during its own build is
  /// version-dependent and can throw before the first value exists; a map here
  /// is deterministic and testable.
  final _seen = <String, Set<String>>{};

  Future<void> check({
    required String userId,
    required String? signedInUserId,
    required List<EarnedBadge> badges,
  }) async {
    // The trap §0 found in real data: opening a friend's field guide
    // evaluates and stamps *their* badges, which is correct. Announcing it
    // would tell you that you earned something you did not.
    if (userId != signedInUserId) return;

    if (!await prefs.isEnabled(NotificationChannel.milestones)) return;

    final earnedNow = {
      for (final b in badges)
        if (b.earned) b.id,
    };

    // The first sighting of a user's badges seeds silently. Without this,
    // opening the app would announce every badge you have ever earned, every
    // launch -- which is precisely the over-notifying §21 forbids.
    final previous = _seen[userId];
    _seen[userId] = earnedNow;
    if (previous == null) return;

    for (final badge in badges) {
      if (!badge.earned || previous.contains(badge.id)) continue;
      await notifications.show(
        SpotlyNotification(
          // Per badge, so unlocking two at once shows two and re-checking the
          // same one replaces rather than stacks.
          id: 'milestone-${badge.id}',
          title: 'Badge earned — ${badge.name}',
          body: badge.description,
          route: '/profile',
        ),
      );
    }
  }
}
```

- [ ] **Step 4: Call it where badges are already evaluated**

`badgesProvider(userId)` is the one place that produces an `EarnedBadge` list. Compare its
previous value with the new one:

One watcher for the app's lifetime, so its memory survives across rebuilds:

```dart
/// One instance, because the watcher remembers what it has already seen.
/// A new one per rebuild would treat every read as a first look and stay
/// permanently silent.
final milestoneWatcherProvider = Provider<MilestoneWatcher>(
  (ref) => MilestoneWatcher(
    notifications: ref.watch(notificationServiceProvider),
    prefs: ref.watch(notificationPrefsProvider),
  ),
);
```

and in `badgesProvider`:

```dart
final badgesProvider = FutureProvider.family<List<EarnedBadge>, String>((
  ref,
  userId,
) async {
  final badges = await ref.watch(collectionRepositoryProvider).badges(userId);

  // Fire-and-forget: a notification must never delay or fail the screen that
  // triggered it.
  unawaited(
    ref.read(milestoneWatcherProvider).check(
      userId: userId,
      signedInUserId: ref.read(myUserIdProvider),
      badges: badges,
    ),
  );

  return badges;
});
```

`unawaited` needs `dart:async`.

- [ ] **Step 5: Run the tests**

Run: `flutter test`
Expected: all green.

- [ ] **Step 6: Mutation-check the scoping**

Definition of done item 8, and the reason this task exists.

Temporarily delete `if (userId != signedInUserId) return;`.

Run: `flutter test test/milestone_notification_test.dart`
Expected: **FAIL** on "a friend's badge notifies nobody".

Then restore it and instead invert it to `if (userId == signedInUserId) return;`.
Expected: **FAIL** on "a newly earned badge notifies me".

Two mutations: a rule that never notifies passes the first test and is useless.

- [ ] **Step 7: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(notify): badge milestones, scoped to the signed-in user"
```

---

### Task 3: Geofences for friends' unconfirmed animals

**Files:**
- Create: `lib/core/notifications/native_geofence_service.dart`
- Create: `test/fakes/fake_geofence_service.dart`
- Modify: `lib/features/notifications/notification_providers.dart`
- Create: `lib/features/notifications/nearby_fences.dart`
- Modify: `lib/main.dart`, `android/app/src/main/AndroidManifest.xml`
- Create: `test/nearby_fences_test.dart`

**Interfaces:**
- Produces: `fencesFor({friends, animals, mySightings, centre})` returning `List<GeofenceRequest>`, and a `NearbyFenceController` that applies them.

**The selection is pure and fully tested; the OS call is behind the interface.** Whether Android
delivers a crossing is Task 6's job — what Spotly *asks for* is settled here.

- [ ] **Step 1: Write the failing test**

Create `test/nearby_fences_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/notifications/nearby_fences.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/friend.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/spotly_user.dart';

const _centre = GeoPoint(lat: 12.9716, lng: 77.5946);

SpotlyUser _user(String id, String name) =>
    SpotlyUser(id: id, displayName: name, createdAt: DateTime(2026, 8, 1));

Friend _friend(String id, String name) =>
    Friend(id: 'f-$id', user: _user(id, name), since: DateTime(2026, 9, 1));

Animal _animal(String id, String owner, {double dLat = 0.001}) => Animal(
  id: id,
  name: id,
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: GeoPoint(lat: _centre.lat + dLat, lng: _centre.lng),
  sightingCount: 0,
  lastSeenAt: DateTime(2026, 9, 1),
  createdBy: owner,
);

void main() {
  test('no friends means no fences', () {
    // The feature is invisible until you add someone, which is honest: a
    // nudge about a stranger's animal is not what §21 describes.
    final fences = fencesFor(
      friends: const [],
      animals: [_animal('a1', 'seed-u-arun')],
      confirmedAnimalIds: const {},
      centre: _centre,
    );
    expect(fences, isEmpty);
  });

  test('only friends animals are fenced', () {
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [
        _animal('a-friend', 'seed-u-arun'),
        _animal('a-stranger', 'seed-u-priya'),
        _animal('a-mine', 'u-me'),
      ],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.map((f) => f.id), ['a-friend']);
  });

  test('an animal I have already confirmed is not fenced', () {
    // The nudge is "go and see this one". Once seen, it is noise.
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [_animal('a1', 'seed-u-arun'), _animal('a2', 'seed-u-arun')],
      confirmedAnimalIds: const {'a1'},
      centre: _centre,
    );

    expect(fences.map((f) => f.id), ['a2']);
  });

  test('fences are capped well under the platform limit', () {
    // Android allows 100 per app, and each costs battery.
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [
        for (var i = 0; i < 80; i++)
          _animal('a$i', 'seed-u-arun', dLat: 0.0001 * i),
      ],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.length, lessThanOrEqualTo(maxFences));
    expect(maxFences, lessThan(100));
  });

  test('the nearest are kept when there are too many', () {
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [
        for (var i = 0; i < 80; i++)
          _animal('a$i', 'seed-u-arun', dLat: 0.0001 * (80 - i)),
      ],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    // a79 is closest by construction, so it must survive the cap.
    expect(fences.map((f) => f.id), contains('a79'));
  });

  test('a fence radius is wider than the fuzzing', () {
    // Positions are moved ~150m for privacy. A radius tighter than that would
    // fire in the wrong place, or never fire at all.
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [_animal('a1', 'seed-u-arun')],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.single.radiusMetres, greaterThan(150));
  });

  test('an animal with no owner is not fenced', () {
    // createdBy is nullable on the model; a null must not match a friend.
    final fences = fencesFor(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [
        Animal(
          id: 'a-orphan',
          name: 'Orphan',
          speciesId: 's1',
          photoUrl: 'assets/mock/dog.jpg',
          approxLocation: _centre,
          sightingCount: 0,
          lastSeenAt: DateTime(2026, 9, 1),
        ),
      ],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences, isEmpty);
  });
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/nearby_fences_test.dart`
Expected: FAIL — `nearby_fences.dart` does not exist.

- [ ] **Step 3: The selection**

Create `lib/features/notifications/nearby_fences.dart`:

```dart
import '../../shared/models/animal.dart';
import '../../shared/models/friend.dart';
import '../../shared/models/geo_point.dart';
import '../../shared/repositories/geofence_service.dart';
import '../../shared/utils/distance_bucket.dart';

/// Well under Android's 100-per-app limit.
///
/// Each fence costs battery, and the value is in the nearest few: a nudge
/// about the twentieth-closest animal is not a nudge.
const maxFences = 20;

/// Comfortably wider than `approximate()`'s ~150m displacement, so a crossing
/// means "you are near this animal" rather than "you are near where we moved
/// it to".
const fenceRadiusMetres = 400.0;

/// Which animals are worth waking the app for.
///
/// Friends' animals you have not confirmed, nearest first. Pure, so the rule
/// is fully testable without an operating system.
List<GeofenceRequest> fencesFor({
  required List<Friend> friends,
  required List<Animal> animals,
  required Set<String> confirmedAnimalIds,
  required GeoPoint centre,
}) {
  if (friends.isEmpty) return const [];
  final friendIds = {for (final f in friends) f.user.id};

  final candidates = [
    for (final a in animals)
      if (a.createdBy != null &&
          friendIds.contains(a.createdBy) &&
          !confirmedAnimalIds.contains(a.id))
        a,
  ]..sort(
    (x, y) => metresBetween(
      centre,
      x.approxLocation,
    ).compareTo(metresBetween(centre, y.approxLocation)),
  );

  return [
    for (final a in candidates.take(maxFences))
      GeofenceRequest(
        id: a.id,
        centre: a.approxLocation,
        radiusMetres: fenceRadiusMetres,
      ),
  ];
}
```

- [ ] **Step 4: The controller**

Also in `nearby_fences.dart`, a controller that decides whether any fences should exist at all:

```dart
/// Applies [fencesFor] to the operating system, or clears it.
///
/// **Nothing is registered while the switch is off.** Monitoring a location
/// the user declined is a breach, not a bug.
class NearbyFenceController {
  final GeofenceService geofences;
  final NotificationPrefs prefs;

  const NearbyFenceController({required this.geofences, required this.prefs});

  Future<void> refresh({
    required List<Friend> friends,
    required List<Animal> animals,
    required Set<String> confirmedAnimalIds,
    required GeoPoint centre,
  }) async {
    if (!await prefs.isEnabled(NotificationChannel.nearby)) {
      await geofences.clear();
      return;
    }
    // Permission can be revoked in system settings while the switch stays on.
    if (!await geofences.hasPermission()) {
      await geofences.clear();
      return;
    }
    await geofences.replaceAll(
      fencesFor(
        friends: friends,
        animals: animals,
        confirmedAnimalIds: confirmedAnimalIds,
        centre: centre,
      ),
    );
  }
}
```

Add tests for the controller in the same file's test:

```dart
  test('nothing is registered while the switch is off', () async {
    // Definition of done item 10.
    final fences = FakeGeofenceService();
    final prefs = FakeNotificationPrefs()
      ..values[NotificationChannel.nearby] = false;

    await NearbyFenceController(geofences: fences, prefs: prefs).refresh(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [_animal('a1', 'seed-u-arun')],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.registered, isEmpty);
    expect(fences.cleared, isTrue);
  });

  test('nothing is registered when permission was revoked', () async {
    // The switch can stay on while the user turns the permission off in
    // system settings. Monitoring anyway would be a breach.
    final fences = FakeGeofenceService(granted: false);
    final prefs = FakeNotificationPrefs()
      ..values[NotificationChannel.nearby] = true;

    await NearbyFenceController(geofences: fences, prefs: prefs).refresh(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [_animal('a1', 'seed-u-arun')],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.registered, isEmpty);
  });

  test('with the switch on and permission granted, fences are registered', () async {
    final fences = FakeGeofenceService();
    final prefs = FakeNotificationPrefs()
      ..values[NotificationChannel.nearby] = true;

    await NearbyFenceController(geofences: fences, prefs: prefs).refresh(
      friends: [_friend('seed-u-arun', 'Arun')],
      animals: [_animal('a1', 'seed-u-arun')],
      confirmedAnimalIds: const {},
      centre: _centre,
    );

    expect(fences.registered.map((f) => f.id), ['a1']);
  });
```

- [ ] **Step 5: The fake**

`FakeGeofenceService({bool granted = true})` records `registered`, `cleared`, and
`permissionRequested`.

- [ ] **Step 6: The implementation**

Create `lib/core/notifications/native_geofence_service.dart` wrapping `native_geofence`.

The installed API, read rather than assumed:

```dart
NativeGeofenceManager.instance.initialize();
NativeGeofenceManager.instance.createGeofence(Geofence(...), callback);
NativeGeofenceManager.instance.removeAllGeofences();
NativeGeofenceManager.instance.getRegisteredGeofenceIds();

typedef GeofenceCallback = Future<void> Function(GeofenceCallbackParams params);
```

`GeofenceCallbackParams` carries `geofences`, `event` and `location` — **no arbitrary payload**.
So the callback receives the fence **id and nothing else**, and the fence id is the animal id.

That has a real consequence: the callback runs in a **separate isolate** with no Riverpod, so to
say "Kiwi is nearby — Arun found this one" it must open its own database connection and look the
animal up. Write that comment where the callback lives:

```dart
// Runs in a background isolate: no providers, no app state, and a second
// Drift connection to the same file. Phase 8's sync must not assume it is
// the only writer.
```

The callback must be a **top-level or static** function, or the plugin cannot resolve its
handle after a reboot.

Manifest additions: `ACCESS_BACKGROUND_LOCATION`, and whatever receiver `native_geofence`
documents. `POST_NOTIFICATIONS` for Android 13+.

- [ ] **Step 7: Run everything**

Run: `flutter test`
Expected: all green.

- [ ] **Step 8: Mutation-check the off switch**

Item 10 is a privacy guarantee, not a feature.

Temporarily remove the `if (!await prefs.isEnabled(...))` guard.

Run: `flutter test test/nearby_fences_test.dart`
Expected: **FAIL** on "nothing is registered while the switch is off".

Then remove the permission guard instead.
Expected: **FAIL** on "nothing is registered when permission was revoked".

- [ ] **Step 9: Commit**

Run: `flutter analyze`
Expected: clean.

```bash
git add -A
git commit -m "feat(notify): geofence friends' unconfirmed animals, and only when asked"
```

---

### Task 4: The Profile tab

**Files:**
- Modify: `lib/features/profile/profile_screen.dart`
- Create: `lib/features/profile/privacy_screen.dart`
- Modify: `lib/features/discoveries/discoveries_screen.dart`
- Modify: `lib/navigation/app_router.dart`
- Modify: `test/discoveries_screen_test.dart`
- Create: `test/profile_screen_test.dart`

**Interfaces:**
- Consumes: `collectionSummaryProvider(me)`, `badgesProvider(me)`, `CollectionStats`, `BadgeWall`, `AuthRepository.signOut()`.

**The badge wall moves off your own Discoveries tab and onto Profile — but stays on a friend's
guide.** Profile can only ever show yours; removing it everywhere would delete the only way to
see a friend's.

- [ ] **Step 1: Write the failing test**

Create `test/profile_screen_test.dart` covering: your name and photo render; the statistics row
matches the summary; the badge wall is present; Notifications and Privacy rows navigate; Sign out
asks first and calls `signOut()` only after confirmation; a signed-out state does not crash.

Add to `test/discoveries_screen_test.dart`:

```dart
  testWidgets('my own guide no longer carries the badge wall', (tester) async {
    // Moved to Profile in Phase 7. Two screens showing one wall is two places
    // to change and two chances to disagree.
    await tester.pumpWidget(_app(FakeCollectionRepository(badges: [...])));
    await tester.pumpAndSettle();

    expect(find.text('BADGES'), findsNothing);
  });
```

and keep `friend_guide_test.dart`'s expectation that a friend's guide **does** show theirs —
adding one if none exists, since that behaviour is now load-bearing rather than incidental.

- [ ] **Step 2: Run to verify it fails**

Run: `flutter test test/profile_screen_test.dart test/discoveries_screen_test.dart`
Expected: FAIL — Profile is still the placeholder, and the wall is still on Discoveries.

- [ ] **Step 3: Move the wall**

In `discoveries_screen.dart`, render `BadgeWall` only when `!isMine`:

```dart
        // Your badges live on Profile since Phase 7; a friend's live here,
        // because Profile can only ever show your own.
        if (!isMine && badges.isNotEmpty) ...[
          const SizedBox(height: 10),
          BadgeWall(badges: badges),
        ],
```

- [ ] **Step 4: The Profile screen**

Rewrite `profile_screen.dart` as a `ConsumerWidget`: an avatar from `SpotlyUser.photoUrl` with an
initial fallback, the display name, "Spotting since {Month Year}" from `createdAt`, then
`CollectionStats` from `collectionSummaryProvider(me)`, then `BadgeWall`, then rows for
Notifications and Privacy, then Sign out.

Sign out shows an `AlertDialog` first. It is not destructive, but on a device holding local-only
discoveries it is alarming enough to deserve a confirmation.

- [ ] **Step 5: Privacy**

Create `privacy_screen.dart`: a short static page saying what Spotly stores, that locations are
approximate and never exact, that nothing has left the device yet, and §22's line verbatim:

```dart
            const Text('Observe responsibly. Do not disturb animals.'),
```

- [ ] **Step 6: Routes**

```dart
      GoRoute(
        path: '/settings/privacy',
        builder: (_, _) => const PrivacyScreen(),
      ),
```

Outside the shell, like the animal card and a friend's guide: somewhere you go and come back
from.

- [ ] **Step 7: Run everything**

Run: `flutter test`
Expected: all green.

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "feat(profile): the Profile tab, and sign out finally reachable"
```

---

### Task 5: Notification settings

**Files:**
- Create: `lib/features/notifications/notification_settings_screen.dart`
- Modify: `lib/navigation/app_router.dart`
- Modify: `lib/features/notifications/notification_providers.dart`
- Create: `test/notification_settings_test.dart`

- [ ] **Step 1: Write the failing test**

Create `test/notification_settings_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/notifications/notification_providers.dart';
import 'package:spotly/features/notifications/notification_settings_screen.dart';
import 'package:spotly/shared/repositories/notification_prefs.dart';

import 'fakes/fake_geofence_service.dart';
import 'fakes/fake_notification_prefs.dart';
import 'fakes/fake_notification_service.dart';

late FakeNotificationPrefs prefs;
late FakeGeofenceService fences;
late FakeNotificationService notifications;

Widget _screen({bool locationGranted = true, bool notifyGranted = true}) {
  prefs = FakeNotificationPrefs();
  fences = FakeGeofenceService(granted: locationGranted);
  notifications = FakeNotificationService(granted: notifyGranted);
  return ProviderScope(
    overrides: [
      notificationPrefsProvider.overrideWithValue(prefs),
      geofenceServiceProvider.overrideWithValue(fences),
      notificationServiceProvider.overrideWithValue(notifications),
    ],
    child: const MaterialApp(home: NotificationSettingsScreen()),
  );
}

Future<void> _toggle(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(SwitchListTile, label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('four switches, two of them disabled with a reason', (
    tester,
  ) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    expect(find.byType(SwitchListTile), findsNWidgets(4));
    expect(find.textContaining('with sync'), findsNWidgets(2));

    final disabled = tester
        .widgetList<SwitchListTile>(find.byType(SwitchListTile))
        .where((s) => s.onChanged == null);
    expect(disabled, hasLength(2));
  });

  testWidgets('turning nearby on asks for background location', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await _toggle(tester, 'Nearby animals');

    expect(fences.permissionRequested, isTrue);
    expect(await prefs.isEnabled(NotificationChannel.nearby), isTrue);
  });

  testWidgets('refusing permission returns the switch to off', (tester) async {
    // A switch that reads "on" while silently failing is worse than one that
    // reads "off".
    await tester.pumpWidget(_screen(locationGranted: false));
    await tester.pumpAndSettle();

    await _toggle(tester, 'Nearby animals');

    expect(await prefs.isEnabled(NotificationChannel.nearby), isFalse);
    expect(find.textContaining('needs location'), findsOneWidget);
    expect(fences.registered, isEmpty);
  });

  testWidgets('turning nearby off clears every fence', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await _toggle(tester, 'Nearby animals');
    await _toggle(tester, 'Nearby animals');

    expect(await prefs.isEnabled(NotificationChannel.nearby), isFalse);
    expect(fences.cleared, isTrue);
  });

  testWidgets('the milestone switch needs no location permission', (
    tester,
  ) async {
    // It costs nothing, so asking would be exactly the over-permissioning
    // §22 warns about.
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await _toggle(tester, 'Badge milestones');

    expect(fences.permissionRequested, isFalse);
  });

  testWidgets('a disabled switch cannot be turned on', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await _toggle(tester, 'Friend discoveries');

    expect(
      await prefs.isEnabled(NotificationChannel.friendDiscovery),
      isFalse,
      reason: 'it has nothing to fire on until sync exists',
    );
  });
}
```

- [ ] **Step 2: Run to verify it fails**

Expected: FAIL — the screen does not exist.

- [ ] **Step 3: The screen**

A `ConsumerStatefulWidget` reading all four channels. For each:

- `channel.available == false` → disabled, subtitle "Arrives with sync"
- milestones → toggles the preference, no permission
- nearby → on: `ensurePermission()` on notifications, then
  `geofences.requestPermission()`; only if both succeed does the preference go true and the
  fences refresh. Off: preference false, then `geofences.clear()`

The refusal message names what is missing rather than saying "failed".

- [ ] **Step 4: The route**

```dart
      GoRoute(
        path: '/settings/notifications',
        builder: (_, _) => const NotificationSettingsScreen(),
      ),
```

- [ ] **Step 5: Run everything**

Run: `flutter test`
Expected: all green.

- [ ] **Step 6: Mutation-check the refusal path**

Temporarily set the preference true regardless of the permission result.

Run: `flutter test test/notification_settings_test.dart`
Expected: **FAIL** on "refusing permission returns the switch to off".

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat(notify): settings, and a switch that cannot lie about permission"
```

---

### Task 6: Device verification

**Files:** none, unless it finds something. Every phase from 4 onward has found something a green
suite did not; two of those were only visible by looking at pixels.

- [ ] **Step 1: Build and install**

```bash
flutter build apk --debug --dart-define-from-file=env.json
```

Remember `PUB_CACHE` on this machine. Install over the existing install — it has a signed-in
session, a friend, and two discoveries.

- [ ] **Step 2: Profile**

Open it. Expect your name, photo, "Spotting since Sep 2026", the statistics row matching
Discoveries, the badge wall, and three rows beneath.

Then open Discoveries and confirm the wall is **not** there, and open Arun's guide and confirm
his **is**.

- [ ] **Step 3: A milestone notification**

With the milestone switch on, capture an animal — that earns nothing new if First Spot is
already held, so instead confirm sightings until a new badge crosses, or clear app data and
capture once.

Expect one notification naming the badge, and tapping it to open Profile.

- [ ] **Step 4: The trap, on device**

Open Arun's field guide. **No notification may appear.** This is the finding from §0 of the
spec, checked where it was found.

- [ ] **Step 5: The nearby switch**

Turn it on. Expect the system background-location dialog. **Refuse it**, and confirm the switch
returns to off with a message naming the permission.

Then turn it on and allow. Confirm fences are registered:

```bash
adb shell dumpsys location | head -40
```

- [ ] **Step 6: Cross a fence**

```bash
adb emu geo fix 77.5946 12.9716
```

Move the mock location to within a fenced animal's radius and wait. Expect one notification
naming the animal and its finder, carrying §22's line, opening the animal card.

Geofence delivery on an emulator is unreliable and may need several minutes or a location
toggle. If it does not fire, say so rather than claiming it did — Phase 4 recorded a shimmer
that never rendered, and that entry was worth more than a clean sheet.

- [ ] **Step 7: The off switch, on device**

Turn Nearby off. Confirm no fences remain:

```bash
adb shell dumpsys location | grep -i geofence
```

- [ ] **Step 8: Preferences survive a restart**

Force-stop, reopen, check the switches read what you left them at.

- [ ] **Step 9: Sign out**

Confirm it asks first, and that cancelling does nothing. Then sign out and back in — the
handover must not claim anything, per Phase 5.

- [ ] **Step 10: Full check**

```bash
flutter analyze
```

```bash
flutter test
```

```bash
flutter build apk --debug --dart-define-from-file=env.json
```

- [ ] **Step 11: Record what was found**

Append a verification section to the spec, including whatever did **not** work. Every phase so
far has had one of those, and they have been the most useful lines in the record.

```bash
git add -A
git commit -m "docs(notify): Phase 7 device verification record"
```

---

## Verification checklist

| # | Done when | Proved by |
|---|---|---|
| 1 | Profile shows your name, photo and start month | Task 4 test · Task 6 Step 2 |
| 2 | Statistics match Discoveries | Task 4 — one provider |
| 3 | Wall on Profile, off your Discoveries, on a friend's | Task 4 tests · Task 6 Step 2 |
| 4 | Sign out works and asks first | Task 4 test · Task 6 Step 9 |
| 5 | Privacy carries §22's line | Task 4 |
| 6 | Four switches, two disabled with a reason | Task 5 test |
| 7 | Preferences survive a restart | Task 1 test · Task 6 Step 8 |
| 8 | **A badge notifies me; a friend's notifies nobody** | Task 2, two mutations · Task 6 Steps 3–4 |
| 9 | Refusing permission returns the switch to off | Task 5 test + mutation · Task 6 Step 5 |
| 10 | **No geofence while the switch is off** | Task 3, two mutations · Task 6 Step 7 |
| 11 | Fences are friends' unconfirmed animals, capped | Task 3 tests |
| 12 | A nearby notification names the animal and finder, carries §22's line, opens the card | Task 6 Step 6 |
| 13 | **No notification carries a coordinate or distance** | Task 2 test · Task 3 (no distance in the payload) |
| 14 | No `features/` file imports either package | `architecture_test.dart` |
| 15 | analyze · tests · APK | Task 6 Step 10 |

Items 8, 10 and 13 are the ones that matter, and 8 and 10 get **two** mutations each: a rule
that never notifies passes "a friend's badge notifies nobody" while being useless, and a
controller that never registers passes "nothing while off" the same way.
