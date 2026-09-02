# Spotly Phase 1 — Onboarding & Auth Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Put a Google sign-in wall in front of Spotly, run a six-screen onboarding flow behind it, and hand the 30 seeded animals over to the real signed-in user.

**Architecture:** Supabase owns identity; a Drift `users` row mirrors it locally so all existing Drift-based code keeps working and Phase 8 sync has something to reconcile. Auth reaches feature code only through `AuthRepository`, a pure-Dart interface — the same shape as `AnimalRepository` and `LocationService` in Phase 0. `go_router` gains a `redirect` driven by the auth stream, so no screen handles "am I signed in" itself.

**Tech Stack:** Flutter · Riverpod 3.4.2 · go_router 17.5.0 · Drift 2.34.3 · **supabase_flutter (new)** · **shared_preferences (new)** · geolocator 14.0.3

**Spec:** `docs/superpowers/specs/2026-08-24-spotly-phase1-auth-design.md`

## Global Constraints

Copied verbatim from the spec and from Phase 0. Every task's requirements implicitly include this section.

- **Rule 1 — Feature code must never import infrastructure or vendor packages.** Files under `lib/features/` may depend only on domain models, repository interfaces, and Riverpod providers. Enforced by `test/architecture_test.dart`.
- **Rule 2 — No mocking framework.** Every repository interface is tested through small hand-written fakes in `test/fakes/`.
- **The guard may only be strengthened.** Task 1 adds `package:shared_preferences` to its banned list. That is the only permitted change to `test/architecture_test.dart` in this phase. Removing or weakening any existing ban is forbidden.
- **Two new dependencies only:** `supabase_flutter` and `shared_preferences`. Do **not** add `permission_handler` (location uses the existing `geolocator`) and do **not** add `google_sign_in` (see Task 2).
- **Keep `dependency_overrides: path_provider_android: 2.2.17`.** Removing it breaks the Android build — `2.3.x` pulls in `package:jni`, whose native build fails against NDK 28.
- **Palette:** primary `#22C55E` · secondary `#38BDF8` · discovery `#FACC15` · surface `#FFFFFF` · background `#F0FDF4` · ink `#0F1E17`. Always via `AppColors`, never a literal `Color(0x...)` in a screen.
- **Type:** Fredoka headings, Nunito body, via the existing `AppTheme.light()`.
- **Shape language:** chunky rounding 20–28px, generous padding, thick soft shadows.
- **Never commit Supabase credentials.** URL and publishable key arrive via `--dart-define-from-file=env.json`. That file is gitignored and already exists at the repo root. The `service_role` key and the Postgres database password must never enter the repo or a build flag.
- **Dart SDK `^3.13.1`**, JDK 21, Flutter 3.47.1+.

---

## File Structure

| Path | Responsibility | Task |
|---|---|---|
| `lib/shared/models/spotly_user.dart` | Pure-Dart user model | 1 |
| `lib/shared/repositories/auth_repository.dart` | Auth interface | 1 |
| `lib/shared/repositories/onboarding_state_repository.dart` | Onboarding-flag interface | 1 |
| `test/fakes/fake_auth_repository.dart` | Hand-written auth fake | 1 |
| `test/fakes/fake_onboarding_state.dart` | In-memory flag fake | 1 |
| `test/architecture_test.dart` | *modify* — add one ban | 1 |
| `lib/core/auth/supabase_auth_repository.dart` | Supabase implementation | 2 |
| `lib/core/onboarding/prefs_onboarding_state.dart` | `shared_preferences` implementation | 2 |
| `android/app/src/main/AndroidManifest.xml` | *modify* — OAuth callback intent-filter | 2 |
| `lib/core/auth/first_signin_handover.dart` | User row + animal reassignment | 3 |
| `lib/features/auth/auth_providers.dart` | Riverpod wiring, no vendor imports | 4 |
| `lib/features/auth/screens/splash_screen.dart` | Brand splash while session restores | 4 |
| `lib/features/auth/screens/welcome_screen.dart` | Value proposition + CTA | 4 |
| `lib/features/auth/screens/sign_in_screen.dart` | Continue with Google | 4 |
| `lib/features/auth/widgets/onboarding_scaffold.dart` | Shared chrome + progress dots | 4 |
| `lib/features/auth/screens/location_screen.dart` | Location rationale + prompt | 5 |
| `lib/features/auth/screens/camera_screen.dart` | Camera rationale, skippable | 5 |
| `lib/features/auth/screens/profile_setup_screen.dart` | Name + photo, marks complete | 5 |
| `lib/navigation/go_router_refresh_stream.dart` | Stream → Listenable adapter | 6 |
| `lib/navigation/app_router.dart` | *modify* — provider + redirect + routes | 6 |
| `lib/main.dart` | *modify* — Supabase init, prefs load, overrides | 6 |

Screens are one file each rather than one big onboarding file: they are independently reviewable, and a reviewer can reject the sign-in screen without rejecting the splash.

---

## Task Dependency Note

**Task 2 is blocked** until these exist. Nothing else is.

1. ~~Supabase project URL + publishable key~~ — **done**, in the gitignored `env.json` (project `izjztkwvfnolrvbirquv`, region `ap-northeast-1`)
2. A Google Cloud OAuth **Web application** client — ID *and* secret — pasted into Supabase → Authentication → Providers → Google, with `https://izjztkwvfnolrvbirquv.supabase.co/auth/v1/callback` as an authorised redirect URI
3. `io.spotly.app://login-callback` added under Supabase → Authentication → URL Configuration → Redirect URLs

**Web, not Android.** `signInWithOAuth` sends the user to Google via *Supabase's* servers, so the credential needs a client secret and a redirect URI — neither of which an Android OAuth client has. An Android client is only used by the native `google_sign_in` flow, which this plan does not use.

Already created and recorded here so it is not re-derived later (neither value is secret):

| | |
|---|---|
| Android client ID | `707879549692-2olni8qbjj89eh0niiel5rf858sjknmc.apps.googleusercontent.com` |
| Debug keystore SHA-1 | `F6:C4:A9:77:7C:A8:E4:4C:13:F1:B0:17:AF:44:AB:30:E0:D7:D6:F0` |
| Package name | `tech.spotly.spotly` |

Unused by this plan. Kept because switching to the native flow later needs both, and the SHA-1 is tedious to regenerate. A **release** build has a different fingerprint and must be registered separately.

Tasks 1 and 3–6 build and pass entirely against the fakes. If Task 2 is blocked when reached, **skip it and continue**; the app runs on `FakeAuthRepository` until it lands.

---

### Task 1: Auth contracts, fakes, and the guard ban

**Files:**
- Create: `lib/shared/models/spotly_user.dart`
- Create: `lib/shared/repositories/auth_repository.dart`
- Create: `lib/shared/repositories/onboarding_state_repository.dart`
- Create: `test/fakes/fake_auth_repository.dart`
- Create: `test/fakes/fake_onboarding_state.dart`
- Create: `test/auth_contract_test.dart`
- Modify: `test/architecture_test.dart:6-7` (add one banned package)
- Modify: `pubspec.yaml` (add two dependencies)

**Interfaces:**
- Consumes: nothing from earlier tasks.
- Produces: `SpotlyUser({required String id, required String displayName, String? photoUrl, required DateTime createdAt})` · `AuthRepository` with `SpotlyUser? get currentUser`, `Stream<SpotlyUser?> authStateChanges()`, `Future<SpotlyUser> signInWithGoogle()`, `Future<void> signOut()` · `OnboardingStateRepository` with `Future<bool> isComplete()`, `Future<void> markComplete()` · `FakeAuthRepository({SpotlyUser? initialUser, SpotlyUser? signInResult})` exposing `bool signOutCalled` · `FakeOnboardingState({bool complete = false})`.

**Why `SpotlyUser` and not `User`:** `supabase_flutter` exports its own `User`. Phase 0 Task 4 lost time to exactly this kind of collision. The name is deliberate — do not "simplify" it.

- [ ] **Step 1: Add the two dependencies**

```bash
flutter pub add supabase_flutter shared_preferences
```

Then confirm `dependency_overrides: path_provider_android: 2.2.17` is still present in `pubspec.yaml`. If `pub add` removed or moved it, put it back — the Android build fails without it.

- [ ] **Step 2: Write the failing contract test**

Create `test/auth_contract_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_onboarding_state.dart';

final _alice = SpotlyUser(
  id: 'sb-uuid-1',
  displayName: 'Alice',
  photoUrl: 'https://example.com/a.jpg',
  createdAt: DateTime(2026, 8, 24),
);

void main() {
  test('starts signed out when given no initial user', () {
    final auth = FakeAuthRepository();
    expect(auth.currentUser, isNull);
  });

  test('starts signed in when given an initial user', () {
    final auth = FakeAuthRepository(initialUser: _alice);
    expect(auth.currentUser, _alice);
  });

  test('signInWithGoogle returns the user and updates currentUser', () async {
    final auth = FakeAuthRepository(signInResult: _alice);
    final result = await auth.signInWithGoogle();
    expect(result, _alice);
    expect(auth.currentUser, _alice);
  });

  test('authStateChanges emits the user on sign in and null on sign out', () async {
    final auth = FakeAuthRepository(signInResult: _alice);
    final emitted = <SpotlyUser?>[];
    final sub = auth.authStateChanges().listen(emitted.add);

    await auth.signInWithGoogle();
    await auth.signOut();
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    expect(emitted, [_alice, null]);
  });

  test('signOut clears currentUser', () async {
    final auth = FakeAuthRepository(initialUser: _alice);
    await auth.signOut();
    expect(auth.currentUser, isNull);
    expect(auth.signOutCalled, isTrue);
  });

  test('SpotlyUser equality is by value, not identity', () {
    final a = SpotlyUser(id: 'x', displayName: 'A', createdAt: DateTime(2026));
    final b = SpotlyUser(id: 'x', displayName: 'A', createdAt: DateTime(2026));
    expect(a, b);
    expect(a.hashCode, b.hashCode);
  });

  test('onboarding flag starts false and latches true', () async {
    final flag = FakeOnboardingState();
    expect(await flag.isComplete(), isFalse);
    await flag.markComplete();
    expect(await flag.isComplete(), isTrue);
  });
}
```

Value equality on `SpotlyUser` is not decoration: Task 6 compares users to decide whether to redirect, and identity comparison would redirect on every stream rebuild.

- [ ] **Step 3: Run the test to verify it fails**

Run: `flutter test test/auth_contract_test.dart`
Expected: FAIL — `Target of URI doesn't exist: 'package:spotly/shared/models/spotly_user.dart'`.

- [ ] **Step 4: Write the model**

Create `lib/shared/models/spotly_user.dart`:

```dart
/// A signed-in Spotly user.
///
/// Named [SpotlyUser] rather than `User` because `supabase_flutter` exports
/// its own `User`; keeping the names distinct avoids an import alias at
/// every call site. Pure Dart — no package imports — so feature code and
/// tests can use it freely.
class SpotlyUser {
  final String id;
  final String displayName;
  final String? photoUrl;
  final DateTime createdAt;

  const SpotlyUser({
    required this.id,
    required this.displayName,
    this.photoUrl,
    required this.createdAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpotlyUser &&
          other.id == id &&
          other.displayName == displayName &&
          other.photoUrl == photoUrl &&
          other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, displayName, photoUrl, createdAt);

  @override
  String toString() => 'SpotlyUser($id, $displayName)';
}
```

- [ ] **Step 5: Write the two interfaces**

Create `lib/shared/repositories/auth_repository.dart`:

```dart
import '../models/spotly_user.dart';

/// How the app authenticates. Pure Dart, zero package imports.
///
/// Implemented by `SupabaseAuthRepository` in `lib/core/auth/` and by
/// `FakeAuthRepository` in tests. Adding Apple Sign-In later means adding
/// one method here, not restructuring anything.
abstract interface class AuthRepository {
  /// The signed-in user, or null. Reads synchronously from a restored session.
  SpotlyUser? get currentUser;

  /// Emits on every sign-in and sign-out. Drives the router redirect.
  Stream<SpotlyUser?> authStateChanges();

  Future<SpotlyUser> signInWithGoogle();

  Future<void> signOut();
}
```

Create `lib/shared/repositories/onboarding_state_repository.dart`:

```dart
/// Whether this device has finished the onboarding flow.
///
/// Deliberately NOT stored in Drift: this is device-local UI state that
/// will never sync, and Phase 8's sync loop iterates `sync_state` to decide
/// what to push. A row named `onboarding` in there would be a trap.
abstract interface class OnboardingStateRepository {
  Future<bool> isComplete();
  Future<void> markComplete();
}
```

- [ ] **Step 6: Write the fakes**

Create `test/fakes/fake_auth_repository.dart`:

```dart
import 'dart:async';

import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  final SpotlyUser? signInResult;
  final _controller = StreamController<SpotlyUser?>.broadcast();

  SpotlyUser? _current;
  bool signOutCalled = false;

  FakeAuthRepository({SpotlyUser? initialUser, this.signInResult})
      : _current = initialUser;

  @override
  SpotlyUser? get currentUser => _current;

  @override
  Stream<SpotlyUser?> authStateChanges() => _controller.stream;

  @override
  Future<SpotlyUser> signInWithGoogle() async {
    final user = signInResult;
    if (user == null) {
      throw StateError('FakeAuthRepository needs a signInResult to sign in');
    }
    _current = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<void> signOut() async {
    signOutCalled = true;
    _current = null;
    _controller.add(null);
  }

  void dispose() => _controller.close();
}
```

Create `test/fakes/fake_onboarding_state.dart`:

```dart
import 'package:spotly/shared/repositories/onboarding_state_repository.dart';

class FakeOnboardingState implements OnboardingStateRepository {
  bool _complete;
  FakeOnboardingState({bool complete = false}) : _complete = complete;

  @override
  Future<bool> isComplete() async => _complete;

  @override
  Future<void> markComplete() async => _complete = true;
}
```

- [ ] **Step 7: Run the test to verify it passes**

Run: `flutter test test/auth_contract_test.dart`
Expected: PASS, 7 tests.

- [ ] **Step 8: Strengthen the architecture guard**

In `test/architecture_test.dart`, change the banned list to include `shared_preferences`:

```dart
    const banned = ['package:drift', 'package:flutter_map', 'package:geolocator',
                    'package:supabase', 'package:sqlite',
                    'package:shared_preferences'];
```

This is the **only** sanctioned edit to this file. Do not remove or reword any existing entry.

- [ ] **Step 9: Prove the new ban actually catches something**

The guard passing means nothing until you have seen it fail. Create a throwaway offender:

```bash
printf "import 'package:shared_preferences/shared_preferences.dart';\n" > lib/features/_probe.dart
```

Run: `flutter test test/architecture_test.dart`
Expected: **FAIL**, listing `lib/features/_probe.dart imports package:shared_preferences`.

If it passes, the ban is not wired up — fix it before continuing. Then remove the probe:

```bash
rm lib/features/_probe.dart
```

Run: `flutter test test/architecture_test.dart`
Expected: PASS.

- [ ] **Step 10: Run the whole suite and commit**

Run: `flutter analyze && flutter test`
Expected: analyzer clean, all tests green (19 existing + 7 new).

```bash
git add pubspec.yaml pubspec.lock lib/shared test/fakes test/auth_contract_test.dart test/architecture_test.dart
git commit -m "feat(auth): AuthRepository and OnboardingStateRepository contracts"
```

---

### Task 2: Supabase auth + shared_preferences implementations

> **BLOCKED** until the four external items in "Task Dependency Note" exist. If they do not, skip this task and continue with Task 3 — everything else runs on `FakeAuthRepository`.

**Files:**
- Create: `lib/core/auth/supabase_auth_repository.dart`
- Create: `lib/core/onboarding/prefs_onboarding_state.dart`
- Create: `test/prefs_onboarding_state_test.dart`
- Modify: `android/app/src/main/AndroidManifest.xml`

**Interfaces:**
- Consumes: `AuthRepository`, `OnboardingStateRepository`, `SpotlyUser` from Task 1.
- Produces: `SupabaseAuthRepository(SupabaseClient client)` · `PrefsOnboardingState(SharedPreferences prefs)` · `const supabaseUrl` and `const supabaseAnonKey` top-level constants read from `String.fromEnvironment`.

**Why no `google_sign_in` package:** Supabase can drive Google OAuth through the system browser with `signInWithOAuth`, which needs a deep-link intent-filter but no third dependency. The native `google_sign_in` route gives a slightly nicer bottom-sheet, at the cost of an extra package plus a second web client ID. The spec commits to two new dependencies; stay there.

- [ ] **Step 1: Register the OAuth callback deep link**

In `android/app/src/main/AndroidManifest.xml`, inside the existing `<activity android:name=".MainActivity">`, add a second intent-filter alongside the existing MAIN/LAUNCHER one:

```xml
<intent-filter>
    <action android:name="android.intent.action.VIEW" />
    <category android:name="android.intent.category.DEFAULT" />
    <category android:name="android.intent.category.BROWSABLE" />
    <data android:scheme="io.spotly.app" android:host="login-callback" />
</intent-filter>
```

Then add `io.spotly.app://login-callback` to **Supabase → Authentication → URL Configuration → Redirect URLs**. A mismatch here is the single most common cause of a sign-in that opens the browser and never comes back.

- [ ] **Step 2: Write the failing test for the preferences implementation**

Create `test/prefs_onboarding_state_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotly/core/onboarding/prefs_onboarding_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reports false before onboarding and true after', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = PrefsOnboardingState(prefs);

    expect(await state.isComplete(), isFalse);
    await state.markComplete();
    expect(await state.isComplete(), isTrue);
  });

  test('reads a value written by a previous app run', () async {
    SharedPreferences.setMockInitialValues({'onboarding_complete': true});
    final prefs = await SharedPreferences.getInstance();
    expect(await PrefsOnboardingState(prefs).isComplete(), isTrue);
  });
}
```

The second test is the one that matters: it proves the key string is stable across runs. A typo'd key would pass the first test and fail this one.

- [ ] **Step 3: Run the test to verify it fails**

Run: `flutter test test/prefs_onboarding_state_test.dart`
Expected: FAIL — `Target of URI doesn't exist: 'package:spotly/core/onboarding/prefs_onboarding_state.dart'`.

- [ ] **Step 4: Write the preferences implementation**

Create `lib/core/onboarding/prefs_onboarding_state.dart`:

```dart
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/repositories/onboarding_state_repository.dart';

/// Stores the onboarding-complete flag in [SharedPreferences].
///
/// Takes an already-resolved [SharedPreferences] rather than calling
/// `getInstance()` itself, so `main()` can load it once and tests can
/// inject mock initial values.
class PrefsOnboardingState implements OnboardingStateRepository {
  static const _key = 'onboarding_complete';

  final SharedPreferences _prefs;
  const PrefsOnboardingState(this._prefs);

  @override
  Future<bool> isComplete() async => _prefs.getBool(_key) ?? false;

  @override
  Future<void> markComplete() async => _prefs.setBool(_key, true);
}
```

- [ ] **Step 5: Run the test to verify it passes**

Run: `flutter test test/prefs_onboarding_state_test.dart`
Expected: PASS, 2 tests.

- [ ] **Step 6: Write the Supabase auth implementation**

Create `lib/core/auth/supabase_auth_repository.dart`:

```dart
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../shared/models/spotly_user.dart';
import '../../shared/repositories/auth_repository.dart';

/// Supabase project configuration, supplied at build time so no credentials
/// live in the repo:
///
///   flutter run --dart-define-from-file=env.json
///
/// `env.json` sits at the repo root and is gitignored. SUPABASE_ANON_KEY
/// holds the *publishable* key (`sb_publishable_...`), which is designed to
/// ship inside the client and is constrained by row-level security.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

/// Redirect target registered in the Android manifest and in the Supabase
/// dashboard. These three must match exactly.
const supabaseRedirect = 'io.spotly.app://login-callback';

/// [AuthRepository] backed by Supabase Auth with Google as the only provider.
///
/// The only file in the app allowed to import `supabase_flutter` besides
/// `main.dart`'s initialisation call.
class SupabaseAuthRepository implements AuthRepository {
  final SupabaseClient _client;
  const SupabaseAuthRepository(this._client);

  @override
  SpotlyUser? get currentUser => _map(_client.auth.currentUser);

  @override
  Stream<SpotlyUser?> authStateChanges() =>
      _client.auth.onAuthStateChange.map((event) => _map(event.session?.user));

  @override
  Future<SpotlyUser> signInWithGoogle() async {
    await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: supabaseRedirect,
    );

    // signInWithOAuth returns as soon as the browser opens. The session
    // arrives later via the deep link, so wait for the stream rather than
    // reading currentUser immediately.
    final session = await _client.auth.onAuthStateChange
        .map((e) => e.session)
        .firstWhere((s) => s != null)
        .timeout(const Duration(minutes: 3));

    final user = _map(session!.user);
    if (user == null) {
      throw StateError('Signed in but Supabase returned no user');
    }
    return user;
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  /// Google gives the display name as `full_name` or `name` depending on
  /// the account; falling back to the email local-part keeps the profile
  /// screen from opening with an empty field.
  static SpotlyUser? _map(User? u) {
    if (u == null) return null;
    final meta = u.userMetadata ?? const <String, dynamic>{};
    final name = (meta['full_name'] ?? meta['name']) as String?;
    return SpotlyUser(
      id: u.id,
      displayName: name?.trim().isNotEmpty == true
          ? name!.trim()
          : (u.email?.split('@').first ?? 'Explorer'),
      photoUrl: (meta['avatar_url'] ?? meta['picture']) as String?,
      createdAt: DateTime.tryParse(u.createdAt) ?? DateTime.now(),
    );
  }
}
```

There is deliberately no unit test for this class. It is a thin adapter over a network SDK; a test would only assert that the mapping code is the mapping code. It is verified for real in Task 6 Step 7 on the emulator, which is the only place it can actually be proven.

- [ ] **Step 7: Verify it compiles and commit**

Run: `flutter analyze`
Expected: no issues.

Run: `flutter test`
Expected: all green.

```bash
git add lib/core/auth lib/core/onboarding test/prefs_onboarding_state_test.dart android/app/src/main/AndroidManifest.xml
git commit -m "feat(auth): Supabase Google sign-in and preferences-backed onboarding flag"
```

---

### Task 3: First-sign-in handover

**Files:**
- Create: `lib/shared/repositories/sign_in_handover.dart`
- Create: `lib/core/auth/first_signin_handover.dart`
- Create: `test/first_signin_handover_test.dart`

**Interfaces:**
- Consumes: `SpotlyUser` (Task 1); `AppDatabase`, `AppDatabase.forTesting`, `seedIfEmpty` (Phase 0).
- Produces: `SignInHandover` interface with `Future<void> run(SpotlyUser user)` · `FirstSignInHandover(AppDatabase db) implements SignInHandover`, with `static const seedOwnerId = 'u1'`.

**Why an interface for a one-method class:** Task 4's sign-in screen has to trigger this, and `FirstSignInHandover` imports Drift. Feature code importing it directly would breach Rule 1 — and the guard would *not* catch it, since the offending import string is `package:spotly/core/...`, not `package:drift`. The interface is what keeps the rule real here rather than merely enforced.

**What this fixes:** `seedIfEmpty` writes all 30 animals with `createdBy: 'u1'` and creates **no** `users` row at all — verified in `lib/core/database/seed_data.dart:42`. So `'u1'` currently points at nothing. On first sign-in this creates the first real user row the app has ever had and moves those 30 animals onto it, which is what makes Phase 5 (Collection — "animals I discovered") possible.

- [ ] **Step 1: Write the failing test**

Create `test/first_signin_handover_test.dart`:

```dart
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/auth/first_signin_handover.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/shared/models/spotly_user.dart';

final _alice = SpotlyUser(
  id: 'sb-uuid-1',
  displayName: 'Alice',
  photoUrl: 'https://example.com/a.jpg',
  createdAt: DateTime(2026, 8, 24),
);

Future<AppDatabase> _seededDb() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  return db;
}

void main() {
  test('creates the local user row from the signed-in user', () async {
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final users = await db.select(db.users).get();
    expect(users, hasLength(1));
    expect(users.single.id, 'sb-uuid-1');
    expect(users.single.displayName, 'Alice');
    expect(users.single.profilePhoto, 'https://example.com/a.jpg');

    await db.close();
  });

  test('reassigns every seeded animal off the placeholder owner', () async {
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final animals = await db.select(db.animals).get();
    expect(animals, hasLength(30));
    expect(animals.every((a) => a.createdBy == 'sb-uuid-1'), isTrue);
    expect(animals.any((a) => a.createdBy == FirstSignInHandover.seedOwnerId),
        isFalse);

    await db.close();
  });

  test('records the handover in sync_state', () async {
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    final rows = await db.select(db.syncState).get();
    expect(rows.map((r) => r.entity), contains('seed_handover'));
    expect(rows.firstWhere((r) => r.entity == 'seed_handover').lastSyncedAt,
        isNotNull);

    await db.close();
  });

  test('running twice does not duplicate the user or rewrite createdAt',
      () async {
    final db = await _seededDb();
    final handover = FirstSignInHandover(db);

    await handover.run(_alice);

    // Same account, but the caller hands us a later createdAt — as
    // Supabase would on a subsequent session restore. The original row
    // must win: this is what makes the early-return load-bearing, and
    // what fails if someone "simplifies" the guard away into a bare
    // upsert.
    await handover.run(SpotlyUser(
      id: 'sb-uuid-1',
      displayName: 'Alice Renamed',
      createdAt: DateTime(2027, 1, 1),
    ));

    final users = await db.select(db.users).get();
    expect(users, hasLength(1));
    expect(users.single.displayName, 'Alice');
    expect(users.single.createdAt, DateTime(2026, 8, 24));

    await db.close();
  });

  test('does not touch animals a different user already owns', () async {
    final db = await _seededDb();
    await FirstSignInHandover(db).run(_alice);

    await FirstSignInHandover(db).run(SpotlyUser(
      id: 'sb-uuid-2',
      displayName: 'Bob',
      createdAt: DateTime(2026, 9, 1),
    ));

    final animals = await db.select(db.animals).get();
    expect(animals.every((a) => a.createdBy == 'sb-uuid-1'), isTrue,
        reason: 'Bob signing in must not steal Alice\'s discoveries');

    await db.close();
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/first_signin_handover_test.dart`
Expected: FAIL — `Target of URI doesn't exist: 'package:spotly/core/auth/first_signin_handover.dart'`.

- [ ] **Step 3: Write the interface**

Create `lib/shared/repositories/sign_in_handover.dart`:

```dart
import '../models/spotly_user.dart';

/// The one-time work that happens the first time a user signs in on a
/// device. Pure Dart so feature code can depend on it; implemented by
/// `FirstSignInHandover` in `lib/core/auth/`, which owns the database.
abstract interface class SignInHandover {
  Future<void> run(SpotlyUser user);
}
```

- [ ] **Step 4: Write the implementation**

Create `lib/core/auth/first_signin_handover.dart`:

```dart
import 'package:drift/drift.dart';

import '../../shared/models/spotly_user.dart';
import '../../shared/repositories/sign_in_handover.dart';
import '../database/app_database.dart';

/// Runs once, the first time a real user signs in on this device.
///
/// The Phase 0 seed writes 30 animals owned by [seedOwnerId] and no user row
/// at all, so that owner id points at nothing. This creates the real user row
/// and moves those animals onto it — without which Phase 5's "animals I
/// discovered" collection would be empty for every user.
class FirstSignInHandover implements SignInHandover {
  /// The placeholder `createdBy` written by `seedIfEmpty`.
  static const seedOwnerId = 'u1';

  final AppDatabase _db;
  const FirstSignInHandover(this._db);

  @override
  Future<void> run(SpotlyUser user) async {
    final existing = await (_db.select(_db.users)
          ..where((u) => u.id.equals(user.id)))
        .getSingleOrNull();

    // Already handed over on this device. Returning early — rather than
    // upserting — is what stops a later session restore from overwriting
    // the original createdAt.
    if (existing != null) return;

    await _db.transaction(() async {
      await _db.into(_db.users).insert(UsersCompanion.insert(
            id: user.id,
            displayName: user.displayName,
            profilePhoto: Value(user.photoUrl),
            createdAt: user.createdAt,
          ));

      await (_db.update(_db.animals)
            ..where((a) => a.createdBy.equals(seedOwnerId)))
          .write(AnimalsCompanion(createdBy: Value(user.id)));

      await _db.into(_db.syncState).insertOnConflictUpdate(
            SyncStateCompanion.insert(
              entity: 'seed_handover',
              lastSyncedAt: Value(DateTime.now()),
            ),
          );
    });
  }
}
```

The `where(createdBy == seedOwnerId)` clause — rather than a blanket update — is what makes the last test pass: a second user signing in finds no `'u1'` rows left and takes nothing.

- [ ] **Step 5: Run the test to verify it passes**

Run: `flutter test test/first_signin_handover_test.dart`
Expected: PASS, 5 tests.

- [ ] **Step 6: Mutation-check the idempotency guard**

Four Phase 0 tests turned out to be incapable of failing. Prove this one is not.

Temporarily delete the `if (existing != null) return;` line and replace the `insert` with `insertOnConflictUpdate`, then run:

Run: `flutter test test/first_signin_handover_test.dart`
Expected: **FAIL** on "running twice does not duplicate the user or rewrite createdAt" — `displayName` will read `Alice Renamed`.

If every test still passes, the idempotency test is decorative and must be strengthened before you continue. Then restore the original implementation and confirm green again.

- [ ] **Step 7: Commit**

Run: `flutter analyze && flutter test`
Expected: all green.

```bash
git add lib/shared/repositories/sign_in_handover.dart lib/core/auth/first_signin_handover.dart test/first_signin_handover_test.dart
git commit -m "feat(auth): hand seeded animals to the first real user on sign-in"
```

---

### Task 4: Providers and the first three screens

**Files:**
- Create: `lib/features/auth/auth_providers.dart`
- Create: `lib/features/auth/widgets/onboarding_scaffold.dart`
- Create: `lib/features/auth/screens/splash_screen.dart`
- Create: `lib/features/auth/screens/welcome_screen.dart`
- Create: `lib/features/auth/screens/sign_in_screen.dart`
- Create: `test/sign_in_flow_test.dart`

**Interfaces:**
- Consumes: `AuthRepository`, `OnboardingStateRepository`, `SpotlyUser`, `FakeAuthRepository`, `FakeOnboardingState` (Task 1); `SignInHandover` (Task 3).
- Produces: `authRepositoryProvider` · `onboardingStateRepositoryProvider` · `signInHandoverProvider` · `initialOnboardingCompleteProvider` · `onboardingCompleteProvider` (`NotifierProvider<OnboardingCompleteNotifier, bool>` with `Future<void> markDone()`) · `signInControllerProvider` exposing `Future<void> signIn()` · `SplashScreen`, `WelcomeScreen`, `SignInScreen`, `OnboardingScaffold({required int step, required IconData icon, required String title, required String body, required Widget action, Widget? secondary})` with `static const totalSteps = 5`.

**Rule 1 reminder:** every file in this task lives under `lib/features/`. None of them may import `drift`, `flutter_map`, `geolocator`, `supabase` or `shared_preferences`. They talk to interfaces only. The guard will fail the build if you slip.

- [ ] **Step 1: Write the failing test**

Create `test/sign_in_flow_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/auth/screens/sign_in_screen.dart';
import 'package:spotly/features/auth/screens/welcome_screen.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'package:spotly/shared/repositories/sign_in_handover.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_onboarding_state.dart';

final _alice = SpotlyUser(
  id: 'sb-uuid-1',
  displayName: 'Alice',
  createdAt: DateTime(2026, 8, 24),
);

class RecordingHandover implements SignInHandover {
  final calls = <SpotlyUser>[];
  @override
  Future<void> run(SpotlyUser user) async => calls.add(user);
}

Widget _wrap(Widget child, {required FakeAuthRepository auth, SignInHandover? handover}) {
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      signInHandoverProvider.overrideWithValue(handover ?? RecordingHandover()),
      onboardingStateRepositoryProvider.overrideWithValue(FakeOnboardingState()),
      initialOnboardingCompleteProvider.overrideWithValue(false),
    ],
    child: MaterialApp(home: child),
  );
}

void main() {
  testWidgets('welcome screen shows the product promise and a CTA', (tester) async {
    await tester.pumpWidget(_wrap(const WelcomeScreen(), auth: FakeAuthRepository()));
    expect(find.text('Start Exploring'), findsOneWidget);
  });

  testWidgets('sign-in screen offers exactly one provider', (tester) async {
    await tester.pumpWidget(_wrap(const SignInScreen(), auth: FakeAuthRepository()));
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.textContaining('Apple'), findsNothing);
    expect(find.textContaining('Email'), findsNothing);
  });

  testWidgets('tapping sign in authenticates then runs the handover', (tester) async {
    final auth = FakeAuthRepository(signInResult: _alice);
    final handover = RecordingHandover();
    await tester.pumpWidget(_wrap(const SignInScreen(), auth: auth, handover: handover));

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(auth.currentUser, _alice);
    expect(handover.calls, [_alice]);
  });

  testWidgets('a failed sign-in shows an error and does not run the handover',
      (tester) async {
    // No signInResult, so the fake throws.
    final auth = FakeAuthRepository();
    final handover = RecordingHandover();
    await tester.pumpWidget(_wrap(const SignInScreen(), auth: auth, handover: handover));

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(handover.calls, isEmpty);
    expect(find.textContaining('could not sign you in'), findsOneWidget);
  });
}
```

The last test is the one worth having. A sign-in button that silently does nothing on failure is the most common shape of this bug, and it looks identical to a slow network.

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/sign_in_flow_test.dart`
Expected: FAIL — `Target of URI doesn't exist: 'package:spotly/features/auth/auth_providers.dart'`.

- [ ] **Step 3: Write the providers**

Create `lib/features/auth/auth_providers.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/repositories/auth_repository.dart';
import '../../shared/repositories/onboarding_state_repository.dart';
import '../../shared/repositories/sign_in_handover.dart';

/// Interfaces only — no vendor imports. Each of these throws by default and
/// is overridden with a concrete implementation in `main()`, exactly as
/// `explore_providers.dart` does for the map.
final authRepositoryProvider = Provider<AuthRepository>(
    (ref) => throw UnimplementedError('overridden in main()'));

final onboardingStateRepositoryProvider = Provider<OnboardingStateRepository>(
    (ref) => throw UnimplementedError('overridden in main()'));

final signInHandoverProvider = Provider<SignInHandover>(
    (ref) => throw UnimplementedError('overridden in main()'));

/// The onboarding flag as read from disk once at startup, so the router can
/// make a synchronous redirect decision instead of awaiting a Future on
/// every navigation.
final initialOnboardingCompleteProvider = Provider<bool>(
    (ref) => throw UnimplementedError('overridden in main()'));

class OnboardingCompleteNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(initialOnboardingCompleteProvider);

  /// Persists the flag, then flips in-memory state so the router redirects.
  Future<void> markDone() async {
    await ref.read(onboardingStateRepositoryProvider).markComplete();
    state = true;
  }
}

final onboardingCompleteProvider =
    NotifierProvider<OnboardingCompleteNotifier, bool>(
        OnboardingCompleteNotifier.new);

/// Sign-in plus the one-time handover, kept together so no screen has to
/// remember to run the second half.
class SignInController {
  final AuthRepository _auth;
  final SignInHandover _handover;
  const SignInController(this._auth, this._handover);

  Future<void> signIn() async {
    final user = await _auth.signInWithGoogle();
    await _handover.run(user);
  }
}

final signInControllerProvider = Provider<SignInController>((ref) =>
    SignInController(
      ref.watch(authRepositoryProvider),
      ref.watch(signInHandoverProvider),
    ));
```

- [ ] **Step 4: Write the shared onboarding chrome**

Create `lib/features/auth/widgets/onboarding_scaffold.dart`:

```dart
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Shared layout for every onboarding step: a progress row, a big rounded
/// illustration slot, a title, a body, and one or two actions pinned to the
/// bottom. Keeping this in one place is what stops the six screens drifting
/// apart visually.
class OnboardingScaffold extends StatelessWidget {
  /// 1-based position in the flow, used for the progress dots.
  final int step;
  static const totalSteps = 5;

  final IconData icon;
  final String title;
  final String body;
  final Widget action;
  final Widget? secondary;

  const OnboardingScaffold({
    super.key,
    required this.step,
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ProgressDots(step: step),
              const Spacer(),
              Container(
                height: 180,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Icon(icon, size: 84, color: AppColors.primary),
              ),
              const SizedBox(height: 32),
              Text(title,
                  textAlign: TextAlign.center,
                  style: text.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Text(body,
                  textAlign: TextAlign.center,
                  style: text.bodyLarge?.copyWith(
                      color: AppColors.ink.withValues(alpha: 0.65))),
              const Spacer(),
              action,
              if (secondary != null) ...[
                const SizedBox(height: 8),
                secondary!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressDots extends StatelessWidget {
  final int step;
  const _ProgressDots({required this.step});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(OnboardingScaffold.totalSteps, (i) {
        final active = i < step;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          height: 8,
          width: active ? 28 : 8,
          decoration: BoxDecoration(
            color: active
                ? AppColors.primary
                : AppColors.ink.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}
```

- [ ] **Step 5: Write the splash screen**

Create `lib/features/auth/screens/splash_screen.dart`:

```dart
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Shown while `main()` restores the Supabase session. The router replaces
/// it as soon as auth state resolves — there is no timer here, because a
/// fake delay is the thing that makes apps feel slow.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.pets, size: 96, color: Colors.white),
            const SizedBox(height: 20),
            Text('Spotly',
                style: text.displaySmall?.copyWith(
                    color: Colors.white, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('Discover life around you.',
                style: text.bodyLarge
                    ?.copyWith(color: Colors.white.withValues(alpha: 0.9))),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 6: Write the welcome screen**

Create `lib/features/auth/screens/welcome_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/onboarding_scaffold.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 1,
      icon: Icons.explore,
      title: 'Every street is a field guide',
      body: 'Spot an animal, photograph it, and put it on the map. '
          'Someone else will find it tomorrow and confirm your sighting.',
      action: FilledButton(
        onPressed: () => context.go('/signin'),
        child: const Text('Start Exploring'),
      ),
    );
  }
}
```

- [ ] **Step 7: Write the sign-in screen**

Create `lib/features/auth/screens/sign_in_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth_providers.dart';
import '../widgets/onboarding_scaffold.dart';

/// The sign-in wall. One provider, no skip: every discovery needs an owner,
/// so there is no anonymous path to defend later.
///
/// No navigation on success — the router's redirect moves us on when auth
/// state changes. Pushing a route here as well would double-navigate.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(signInControllerProvider).signIn();
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'We could not sign you in. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 2,
      icon: Icons.account_circle,
      title: 'Claim your discoveries',
      body: 'Sign in so the animals you find stay yours — on every device.',
      action: FilledButton.icon(
        onPressed: _busy ? null : _signIn,
        icon: _busy
            ? const SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.login),
        label: const Text('Continue with Google'),
      ),
      secondary: _error == null
          ? null
          : Text(_error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
    );
  }
}
```

- [ ] **Step 8: Run the tests to verify they pass**

Run: `flutter test test/sign_in_flow_test.dart`
Expected: PASS, 4 tests.

- [ ] **Step 9: Confirm the guard still passes, then commit**

Run: `flutter analyze && flutter test`
Expected: analyzer clean, everything green — including `architecture_test.dart`, which proves none of the five new feature files reached for a vendor package.

```bash
git add lib/features/auth test/sign_in_flow_test.dart
git commit -m "feat(auth): providers, onboarding chrome, splash/welcome/sign-in screens"
```

---

### Task 5: Permission and profile screens

**Files:**
- Create: `lib/features/auth/screens/location_screen.dart`
- Create: `lib/features/auth/screens/camera_screen.dart`
- Create: `lib/features/auth/screens/profile_setup_screen.dart`
- Create: `test/onboarding_screens_test.dart`

**Interfaces:**
- Consumes: `OnboardingScaffold`, `authRepositoryProvider`, `onboardingCompleteProvider` (Task 4); `locationServiceProvider` and `LocationService` (Phase 0, `lib/features/explore/explore_providers.dart` and `lib/core/location/location_service.dart` — the interface has `Future<bool> ensurePermission()` and `Future<GeoPoint?> current()`); `FakeLocationService` (`test/fakes/fake_location_service.dart`).
- Produces: `LocationScreen`, `CameraScreen`, `ProfileSetupScreen`.

**Note on the avatar:** `foregroundImage` is null in tests because `_alice` has no `photoUrl`, so the fallback initial renders and no network call is attempted. That is deliberate — `NetworkImage` fails in `flutter_test`, and a test fixture with a photo URL would break the suite for a reason that has nothing to do with onboarding.

**On importing `locationServiceProvider` from `explore_providers.dart`:** it is a provider, so Rule 1 is satisfied, but a second feature now depends on a provider that lives inside a first. Leave it for now — it is one import. If a third consumer appears, move the provider to a shared `lib/features/providers.dart` in that task, not this one.

**Deviation being implemented here:** the PRD asks for the camera permission during onboarding. This screen explains camera use but is **skippable** and requests nothing — the real request happens at first capture in Phase 3. Asking for a permission the app cannot yet exercise earns a denial that is much harder to recover from than one asked in context.

- [ ] **Step 1: Write the failing test**

Create `test/onboarding_screens_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/auth/screens/camera_screen.dart';
import 'package:spotly/features/auth/screens/location_screen.dart';
import 'package:spotly/features/auth/screens/profile_setup_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/spotly_user.dart';
import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_location_service.dart';
import 'fakes/fake_onboarding_state.dart';

final _alice = SpotlyUser(
  id: 'sb-uuid-1',
  displayName: 'Alice',
  createdAt: DateTime(2026, 8, 24),
);

Widget _wrap(
  Widget child, {
  required bool locationGranted,
  FakeOnboardingState? flag,
}) {
  // A real (if tiny) router. These screens navigate with `context.go`,
  // which throws under a plain MaterialApp — so a harness without a router
  // would make every tap test fail for the wrong reason.
  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      GoRoute(path: '/start', builder: (_, __) => child),
      GoRoute(
          path: '/onboarding/camera', builder: (_, __) => const CameraScreen()),
      GoRoute(
          path: '/onboarding/profile',
          builder: (_, __) => const ProfileSetupScreen()),
      GoRoute(path: '/explore', builder: (_, __) => const Text('explore')),
    ],
  );

  return ProviderScope(
    overrides: [
      authRepositoryProvider
          .overrideWithValue(FakeAuthRepository(initialUser: _alice)),
      onboardingStateRepositoryProvider
          .overrideWithValue(flag ?? FakeOnboardingState()),
      initialOnboardingCompleteProvider.overrideWithValue(false),
      locationServiceProvider.overrideWithValue(FakeLocationService(
        granted: locationGranted,
        position: const GeoPoint(lat: 12.9716, lng: 77.5946),
      )),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('granting location advances to the camera step', (tester) async {
    await tester.pumpWidget(_wrap(const LocationScreen(), locationGranted: true));

    await tester.tap(find.text('Enable location'));
    await tester.pumpAndSettle();

    expect(find.text('Your camera is the field notebook'), findsOneWidget);
  });

  testWidgets('denying location explains rather than dead-ends', (tester) async {
    await tester.pumpWidget(_wrap(const LocationScreen(), locationGranted: false));

    await tester.tap(find.text('Enable location'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Settings'), findsOneWidget);
  });

  testWidgets('camera screen requests nothing and can be skipped', (tester) async {
    await tester.pumpWidget(_wrap(const CameraScreen(), locationGranted: true));

    expect(find.text('Maybe later'), findsOneWidget);
    expect(find.text('Sounds good'), findsOneWidget);
  });

  testWidgets('profile pre-fills the name from the signed-in user',
      (tester) async {
    await tester.pumpWidget(
        _wrap(const ProfileSetupScreen(), locationGranted: true));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'Alice'), findsOneWidget);
  });

  testWidgets('finishing the profile persists the onboarding flag',
      (tester) async {
    final flag = FakeOnboardingState();
    await tester.pumpWidget(_wrap(const ProfileSetupScreen(),
        locationGranted: true, flag: flag));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start spotting'));
    await tester.pumpAndSettle();

    expect(await flag.isComplete(), isTrue);
  });

  testWidgets('an empty name cannot finish onboarding', (tester) async {
    final flag = FakeOnboardingState();
    await tester.pumpWidget(_wrap(const ProfileSetupScreen(),
        locationGranted: true, flag: flag));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Start spotting'));
    await tester.pumpAndSettle();

    expect(await flag.isComplete(), isFalse);
    expect(find.textContaining('name'), findsWidgets);
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/onboarding_screens_test.dart`
Expected: FAIL — `Target of URI doesn't exist: 'package:spotly/features/auth/screens/location_screen.dart'`.

- [ ] **Step 3: Write the location screen**

Create `lib/features/auth/screens/location_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../explore/explore_providers.dart';
import '../widgets/onboarding_scaffold.dart';

/// Explains why Spotly wants location before triggering the OS prompt.
///
/// A denial is not a dead end: the map falls back to Bangalore (see
/// `defaultCentre`), so the flow continues either way.
class LocationScreen extends ConsumerStatefulWidget {
  const LocationScreen({super.key});

  @override
  ConsumerState<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends ConsumerState<LocationScreen> {
  bool _denied = false;

  Future<void> _request() async {
    final granted =
        await ref.read(locationServiceProvider).ensurePermission();
    if (!mounted) return;
    if (granted) {
      context.go('/onboarding/camera');
    } else {
      setState(() => _denied = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 3,
      icon: Icons.my_location,
      title: 'Find what is around you',
      body: 'Spotly uses your location to show animals spotted nearby and to '
          'place your own discoveries on the map.',
      action: FilledButton(
        onPressed: _request,
        child: const Text('Enable location'),
      ),
      secondary: _denied
          ? Column(
              children: [
                const Text(
                  'No problem — the map will open on a default area. '
                  'You can turn location on later in Settings.',
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: () => context.go('/onboarding/camera'),
                  child: const Text('Continue'),
                ),
              ],
            )
          : null,
    );
  }
}
```

- [ ] **Step 4: Write the camera screen**

Create `lib/features/auth/screens/camera_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/onboarding_scaffold.dart';

/// Explains the camera without requesting it.
///
/// Deliberate deviation from PRD §9: capture does not exist until Phase 3,
/// and a permission requested long before it is used is usually denied.
/// The real request happens at first capture.
class CameraScreen extends StatelessWidget {
  const CameraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 4,
      icon: Icons.photo_camera,
      title: 'Your camera is the field notebook',
      body: 'When you spot an animal, a photo is what turns it into a '
          'discovery. We will ask for camera access the first time you '
          'capture one.',
      action: FilledButton(
        onPressed: () => context.go('/onboarding/profile'),
        child: const Text('Sounds good'),
      ),
      secondary: TextButton(
        onPressed: () => context.go('/onboarding/profile'),
        child: const Text('Maybe later'),
      ),
    );
  }
}
```

- [ ] **Step 5: Write the profile screen**

Create `lib/features/auth/screens/profile_setup_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../auth_providers.dart';
import '../widgets/onboarding_scaffold.dart';

/// Final onboarding step. Pre-fills the display name from the Google
/// account and marks onboarding complete, which is what lets the router
/// redirect to Explore.
///
/// No photo upload here: that needs Supabase Storage, which is a Phase 8
/// concern. Google's avatar URL is used as-is.
class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  late final TextEditingController _name;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authRepositoryProvider).currentUser;
    _name = TextEditingController(text: user?.displayName ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// First character of the name, or '?' — used when the account has no
  /// Google photo.
  static String _initial(String? name) {
    final trimmed = name?.trim() ?? '';
    return trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();
  }

  Future<void> _finish() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Pick a name other spotters will see');
      return;
    }
    // Marking complete flips onboardingCompleteProvider, and the router's
    // redirect takes us to Explore. No navigation call here.
    await ref.read(onboardingCompleteProvider.notifier).markDone();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authRepositoryProvider).currentUser;
    return OnboardingScaffold(
      step: 5,
      icon: Icons.badge,
      title: 'What should we call you?',
      body: 'This is the name shown on the animals you discover.',
      action: Column(
        children: [
          // Google's avatar, shown but not editable — uploading a new one
          // needs Supabase Storage, which is Phase 8. Falls back to an
          // initial so a photo-less account still looks finished.
          CircleAvatar(
            radius: 36,
            backgroundColor: AppColors.primary.withValues(alpha: 0.15),
            foregroundImage: user?.photoUrl == null
                ? null
                : NetworkImage(user!.photoUrl!),
            child: Text(
              _initial(user?.displayName),
              style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _name,
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              hintText: 'Your name',
              errorText: _error,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _finish,
            child: const Text('Start spotting'),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 6: Run the tests to verify they pass**

Run: `flutter test test/onboarding_screens_test.dart`
Expected: PASS, 6 tests.

- [ ] **Step 7: Commit**

Run: `flutter analyze && flutter test`
Expected: all green, guard included.

```bash
git add lib/features/auth/screens test/onboarding_screens_test.dart
git commit -m "feat(onboarding): location, camera and profile steps"
```

---

### Task 6: Router redirect, wiring, and emulator verification

**Files:**
- Create: `lib/navigation/go_router_refresh_stream.dart`
- Modify: `lib/navigation/app_router.dart` (whole-file change: `appRouter` becomes `appRouterProvider`)
- Modify: `lib/main.dart`
- Create: `test/auth_redirect_test.dart`
- Modify: `test/navigation_test.dart` if it references the old top-level `appRouter`

**Interfaces:**
- Consumes: everything from Tasks 1–5.
- Produces: `appRouterProvider` (`Provider<GoRouter>`) · `GoRouterRefreshStream(Stream<dynamic>)`.

**The breaking change:** `app_router.dart` currently exports a top-level `final appRouter = GoRouter(...)`, built once at import time with no access to Riverpod. A redirect that reads auth state cannot work from there. It becomes a `Provider<GoRouter>`, and `SpotlyApp` becomes a `ConsumerWidget`. Keep `_rootNavigatorKey` outside the provider so it survives rebuilds — a `GlobalKey` recreated on rebuild throws.

- [ ] **Step 1: Write the failing redirect test**

Create `test/auth_redirect_test.dart`. This tests the redirect decision as a pure function of (signed in, onboarding done, location), which is where the bugs actually live:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/navigation/app_router.dart';

void main() {
  group('signed out', () {
    test('is sent to welcome from anywhere else', () {
      expect(authRedirect(signedIn: false, onboardingDone: false, location: '/explore'), '/welcome');
      expect(authRedirect(signedIn: false, onboardingDone: false, location: '/splash'), '/welcome');
      expect(authRedirect(signedIn: false, onboardingDone: true, location: '/profile'), '/welcome');
    });

    test('is left alone on the pre-auth screens', () {
      expect(authRedirect(signedIn: false, onboardingDone: false, location: '/welcome'), isNull);
      expect(authRedirect(signedIn: false, onboardingDone: false, location: '/signin'), isNull);
    });
  });

  group('signed in, onboarding incomplete', () {
    test('is pulled into the onboarding flow', () {
      expect(authRedirect(signedIn: true, onboardingDone: false, location: '/explore'),
          '/onboarding/location');
      expect(authRedirect(signedIn: true, onboardingDone: false, location: '/signin'),
          '/onboarding/location');
    });

    test('may move freely within onboarding', () {
      expect(authRedirect(signedIn: true, onboardingDone: false, location: '/onboarding/location'), isNull);
      expect(authRedirect(signedIn: true, onboardingDone: false, location: '/onboarding/camera'), isNull);
      expect(authRedirect(signedIn: true, onboardingDone: false, location: '/onboarding/profile'), isNull);
    });
  });

  group('signed in, onboarding complete', () {
    test('cannot go back into onboarding or the sign-in wall', () {
      expect(authRedirect(signedIn: true, onboardingDone: true, location: '/welcome'), '/explore');
      expect(authRedirect(signedIn: true, onboardingDone: true, location: '/signin'), '/explore');
      expect(authRedirect(signedIn: true, onboardingDone: true, location: '/onboarding/camera'), '/explore');
      expect(authRedirect(signedIn: true, onboardingDone: true, location: '/splash'), '/explore');
    });

    test('is left alone in the app proper', () {
      expect(authRedirect(signedIn: true, onboardingDone: true, location: '/explore'), isNull);
      expect(authRedirect(signedIn: true, onboardingDone: true, location: '/friends'), isNull);
      expect(authRedirect(signedIn: true, onboardingDone: true, location: '/profile'), isNull);
    });
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/auth_redirect_test.dart`
Expected: FAIL — `authRedirect` is not defined.

- [ ] **Step 3: Write the refresh-stream adapter**

Create `lib/navigation/go_router_refresh_stream.dart`:

```dart
import 'dart:async';

import 'package:flutter/foundation.dart';

/// Adapts a [Stream] to the [Listenable] that `GoRouter.refreshListenable`
/// expects, so the router re-evaluates its redirect on every auth change.
class GoRouterRefreshStream extends ChangeNotifier {
  late final StreamSubscription<dynamic> _sub;

  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
```

- [ ] **Step 4: Extract the redirect rule and turn the router into a provider**

In `lib/navigation/app_router.dart`, add these imports:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/auth_providers.dart';
import '../features/auth/screens/camera_screen.dart';
import '../features/auth/screens/location_screen.dart';
import '../features/auth/screens/profile_setup_screen.dart';
import '../features/auth/screens/sign_in_screen.dart';
import '../features/auth/screens/splash_screen.dart';
import '../features/auth/screens/welcome_screen.dart';
import 'go_router_refresh_stream.dart';
```

Add the redirect rule as a top-level pure function — separated from `GoRouter` precisely so it can be tested without pumping a widget:

```dart
/// Where to send someone, given who they are and where they are heading.
///
/// Returns null to allow the navigation. Pure and synchronous: the
/// onboarding flag is loaded once at startup rather than awaited here,
/// because an async redirect runs on every navigation.
String? authRedirect({
  required bool signedIn,
  required bool onboardingDone,
  required String location,
}) {
  const preAuth = {'/welcome', '/signin'};
  final inOnboarding = location.startsWith('/onboarding');

  if (!signedIn) return preAuth.contains(location) ? null : '/welcome';
  if (!onboardingDone) return inOnboarding ? null : '/onboarding/location';
  return (inOnboarding || preAuth.contains(location) || location == '/splash')
      ? '/explore'
      : null;
}
```

Then replace `final appRouter = GoRouter(...)` with:

```dart
final appRouterProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: GoRouterRefreshStream(auth.authStateChanges()),
    redirect: (context, state) => authRedirect(
      signedIn: auth.currentUser != null,
      onboardingDone: ref.read(onboardingCompleteProvider),
      location: state.matchedLocation,
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (_, __) => const WelcomeScreen()),
      GoRoute(path: '/signin', builder: (_, __) => const SignInScreen()),
      GoRoute(
          path: '/onboarding/location',
          builder: (_, __) => const LocationScreen()),
      GoRoute(
          path: '/onboarding/camera', builder: (_, __) => const CameraScreen()),
      GoRoute(
          path: '/onboarding/profile',
          builder: (_, __) => const ProfileSetupScreen()),

      // ... the existing StatefulShellRoute.indexedStack block, unchanged ...
    ],
  );
});
```

Keep the existing `StatefulShellRoute.indexedStack` and `_AppShell` exactly as they are. `/splash` is the initial location so the first frame is never a flash of Explore before the redirect resolves.

- [ ] **Step 5: Run the redirect test to verify it passes**

Run: `flutter test test/auth_redirect_test.dart`
Expected: PASS, 7 tests.

- [ ] **Step 6: Wire everything in main()**

Replace `lib/main.dart` with:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/auth/first_signin_handover.dart';
import 'core/auth/supabase_auth_repository.dart';
import 'core/database/app_database.dart';
import 'core/database/drift_animal_repository.dart';
import 'core/database/seed_data.dart';
import 'core/location/geolocator_location_service.dart';
import 'core/maps/protomaps_tile_provider.dart';
import 'core/onboarding/prefs_onboarding_state.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_providers.dart';
import 'features/explore/explore_providers.dart';
import 'navigation/app_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Restores any persisted session before the first frame, so the router's
  // very first redirect already knows whether we are signed in.
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);

  final db = AppDatabase();
  await seedIfEmpty(db);

  final prefs = await SharedPreferences.getInstance();
  final onboarding = PrefsOnboardingState(prefs);

  runApp(ProviderScope(
    overrides: [
      animalRepositoryProvider.overrideWithValue(DriftAnimalRepository(db)),
      locationServiceProvider.overrideWithValue(GeolocatorLocationService()),
      tileProviderProvider.overrideWithValue(const ProtomapsTileProvider()),
      authRepositoryProvider
          .overrideWithValue(SupabaseAuthRepository(Supabase.instance.client)),
      signInHandoverProvider.overrideWithValue(FirstSignInHandover(db)),
      onboardingStateRepositoryProvider.overrideWithValue(onboarding),
      initialOnboardingCompleteProvider
          .overrideWithValue(await onboarding.isComplete()),
    ],
    child: const SpotlyApp(),
  ));
}

/// Spotly's root widget: themes the app and hands routing to
/// [appRouterProvider].
class SpotlyApp extends ConsumerWidget {
  const SpotlyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Spotly',
      theme: AppTheme.light(),
      routerConfig: ref.watch(appRouterProvider),
      debugShowCheckedModeBanner: false,
    );
  }
}
```

- [ ] **Step 7: Fix any test that referenced the old top-level router**

Run: `flutter analyze`

If `test/navigation_test.dart` referenced `appRouter`, update it to build the router from a `ProviderContainer` with the fakes overridden. Do not delete the test.

Run: `flutter test`
Expected: everything green.

- [ ] **Step 8: Verify on the emulator**

This is the only place Task 2 is actually proven. Credentials come from the gitignored `env.json`:

```bash
flutter run --dart-define-from-file=env.json
```

If the app launches but every Supabase call fails instantly, `env.json` was not passed: `String.fromEnvironment` returns an empty string rather than throwing, so a missing config looks like a broken network.

Walk the whole flow and confirm each Definition-of-Done item:

1. Cold launch with no session → Splash → Welcome → Sign in
2. "Continue with Google" opens the browser, returns to the app, signs in
3. Onboarding runs: location → camera → profile → Explore
4. Explore shows the 30 markers, now owned by the real user
5. Kill the app (`adb shell am force-stop tech.spotly.spotly`) and relaunch → straight to Explore, no onboarding
6. Sign out → bounced back to `/signin`

If step 2 opens the browser and never returns, the cause is almost always one of: the manifest scheme not matching `supabaseRedirect`, or `io.spotly.app://login-callback` missing from Supabase's Redirect URLs.

- [ ] **Step 9: Capture proof**

```bash
adb exec-out screencap -p > docs/screenshots/04-welcome.png
adb exec-out screencap -p > docs/screenshots/05-sign-in.png
adb exec-out screencap -p > docs/screenshots/06-profile-setup.png
```

Run these one at a time with the relevant screen open. On Windows use PowerShell, not Git Bash — Git Bash rewrites `/sdcard/` paths, and `adb shell screencap /sdcard/x.png` silently writes to the wrong place.

- [ ] **Step 10: Verify the APK still builds, then commit**

```bash
flutter build apk --debug --dart-define-from-file=env.json
```

Expected: success. If it fails on `package:jni` or a clang linker error, `dependency_overrides: path_provider_android: 2.2.17` has gone missing from `pubspec.yaml`.

```bash
git add lib/main.dart lib/navigation test/auth_redirect_test.dart test/navigation_test.dart docs/screenshots
git commit -m "feat(auth): route redirect, app wiring, verified end to end on device"
```

---

## Definition of Done (from the spec)

1. Cold launch, no session → Splash → Welcome → Sign in — *Task 6 Step 8.1*
2. "Continue with Google" completes a real OAuth flow — *Task 6 Step 8.2*
3. First sign-in creates the local user row **and** reassigns the 30 seeded animals — *Task 3*
4. Signing in twice does not duplicate or re-reassign — *Task 3, mutation-checked in Step 5*
5. Permission and profile screens work; onboarding never reappears — *Tasks 5 and 6*
6. Kill and relaunch → session restored → Explore — *Task 6 Step 8.5*
7. Sign out → bounced to `/signin` — *Task 6 Step 8.6*
8. `flutter analyze` clean · all tests green · **no existing guard ban removed or weakened** — *every task*
9. No file under `lib/features/` imports `package:supabase` or `package:shared_preferences` — *Task 1 Step 9*
10. APK builds, installs and runs — *Task 6 Step 10*

## Test count

19 existing + 7 (T1) + 2 (T2) + 5 (T3) + 4 (T4) + 6 (T5) + 7 (T6) = **50**.
