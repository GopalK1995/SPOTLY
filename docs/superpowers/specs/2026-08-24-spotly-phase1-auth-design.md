# Spotly — Phase 1: Onboarding & Auth — Design

**Date:** 2026-08-24
**Status:** Approved (Sections 1–3)
**Source of truth:** `Spotly_Complete_PRD.docx` — this refines it, never contradicts it.
**Builds on:** `2026-08-23-spotly-phase0-map-design.md` (Phase 0, complete)
**Scope:** PRD Phase 1 — splash, onboarding, permissions, profile, authentication. **Auth only.**

---

## Decisions taken during brainstorming

| Question | Decision | Rationale |
|---|---|---|
| Sign-in wall, or explore first? | **Wall first** | One code path; every discovery owned from the start |
| Google only, or Google + Apple? | **Google only** | Apple needs macOS + a paid developer account; cannot be built or tested here. Untested code is what this project's guards exist to prevent. `AuthRepository` makes Apple a later addition, not a rewrite |
| Auth only, or auth + sync? | **Auth only** | Sync is only testable once Capture (Phase 3) produces real data. The PRD's own roadmap puts the offline queue at Phase 8 |
| Who owns the user record? | **Supabase owns identity, mirrored to a local Drift row** | Keeps all existing Drift-based code working; the mirror is what Phase 8 sync needs anyway |

---

## 1. Auth architecture

### Interface — pure Dart, zero package imports

```dart
// lib/shared/repositories/auth_repository.dart
abstract interface class AuthRepository {
  SpotlyUser? get currentUser;
  Stream<SpotlyUser?> authStateChanges();
  Future<SpotlyUser> signInWithGoogle();
  Future<void> signOut();
}
```

```dart
// lib/shared/models/spotly_user.dart
class SpotlyUser {
  final String id, displayName;
  final String? photoUrl;
  final DateTime createdAt;
}
```

**Named `SpotlyUser`, not `User`** — Supabase exports its own `User`. Task 4 of Phase 0 showed what a
name collision costs; avoiding it up front is cheaper than working around it at every call site.

### Placement

| Layer | File | May import Supabase? |
|---|---|---|
| Interface | `lib/shared/repositories/auth_repository.dart` | ❌ pure Dart |
| Implementation | `lib/core/auth/supabase_auth_repository.dart` | ✅ `core/` is exempt |
| Fake | `test/fakes/fake_auth_repository.dart` | ❌ hand-written, no mocking framework |
| Screens | `lib/features/auth/` | ❌ **enforced by `test/architecture_test.dart`** |

`package:supabase` is already on the guard's banned list from Phase 0. The constraint is live before
the code it governs exists — the same ordering that forced Phase 0's map into a better shape.

### Session and routing

`supabase_flutter` persists the session. On launch:

```
main() → Supabase.initialize() → session restored?
   ├── yes → currentUser set  → router lands on /explore
   └── no  → currentUser null → router redirects to /signin
```

`go_router`'s `redirect` reads `authStateChanges()`, so sign-out anywhere bounces to `/signin`
without any screen having to handle it.

### First sign-in handover

On a user's **first** successful sign-in:

1. Upsert a Drift `users` row with the Supabase id, display name and photo URL
2. **Reassign the 30 seeded animals** from `createdBy: 'u1'` to the real user id
3. Write a `sync_state` row `entity: 'seed_handover'` with `lastSyncedAt` = now, so Phase 8 can
   tell locally-seeded data from genuinely synced data

**Verified against the Phase 0 code:** the seed writes `createdBy: 'u1'` for all 30 animals and
creates **no `users` row at all** — so `'u1'` is already a dangling reference today. Step 1 creates
the first real user row this app has ever had.

Step 2 is what makes Phase 5 (Collection — "animals I discovered") work later. Without it those
animals belong to a user that does not exist.

Runs once, guarded by whether a local user row already exists. Tested by signing in twice and
asserting nothing duplicates or re-reassigns — the same idempotency shape as `seedIfEmpty`.

---

## 2. Onboarding screens

Flow, from PRD §9 with one addition:

```
Splash → Welcome → Sign in → Location → Camera → Profile → Explore
                   (added)
```

| Step | Content | Notes |
|---|---|---|
| **Splash** | "Spotly" + *"Discover life around you."* | Verbatim from PRD §9. Shown while the session restores — not a fake delay |
| **Welcome** | One sentence + **"Start Exploring"** | Per PRD §9 |
| **Sign in** | Single "Continue with Google" | **Added.** PRD §9 omits it but §5 requires authentication. Placed after Welcome so people know what the app is before committing, and before permissions so prompts aren't burned on someone who bounces |
| **Location** | Explains why, then the OS prompt | Uses existing `geolocator` |
| **Camera** | Explains why; **skippable** | See deviation below |
| **Profile** | Display name (pre-filled from Google) + optional photo | |
| **Enter** | Lands on Explore | Completion flag in `shared_preferences` — see below; survives restarts |

### Where the onboarding-complete flag lives

**`shared_preferences`**, key `onboarding_complete` — reached only through an
`OnboardingStateRepository` interface (pure Dart, in `lib/shared/repositories/`), implemented in
`lib/core/onboarding/`. Screens never touch `shared_preferences` directly; that would breach Rule 1
exactly as a direct Drift call would.

**Task 1 adds `'package:shared_preferences'` to the guard's banned list.** Without it the guard
bans Drift, `flutter_map`, `geolocator`, Supabase and SQLite but silently permits a preferences call
from a feature screen. This is the *only* sanctioned change to `test/architecture_test.dart` in this
phase, it is specified here in advance rather than decided mid-execution, and it only ever
strengthens the guard. Removing or weakening any existing ban remains forbidden.

Caught in spec self-review: an earlier draft put this in the Drift `sync_state` table. That table is
`entity` (PK) + `lastSyncedAt` (nullable `DateTime`) — it has no value column, and Phase 8's sync
loop will iterate it to decide what to push. A row named `onboarding` sitting in there is a trap for
that future code. Onboarding completion is device-local UI state that will never sync, so it does
not belong in a synced table.

Two alternatives were rejected:

- **A spare column on `users`** — there is none (`id`, `displayName`, `profilePhoto`, `createdAt`),
  and adding one means a schema migration for a non-domain flag.
- **Deriving it from "a local user row exists"** — storage-free and tempting, but the user row is
  written at sign-in while the permission and profile screens come *after*. Someone who signs in and
  then kills the app would land straight on Explore having never granted location or set a name.

### Deviation from PRD §9 — camera permission is deferred

The PRD asks for the camera permission during onboarding. Camera is not used until Phase 3
(Capture). Requesting a permission the app cannot yet exercise invites a denial that is far stickier
than one asked at the moment of first use. The screen is shown and explains the purpose, but is
skippable, and the permission is requested again at first capture.

### Design language

Per PRD §8 and the Phase 0 palette: edge-to-edge, chunky rounding, generous spacing, `#22C55E` on
`#F0FDF4`, Fredoka headings, Nunito body, squash-on-press buttons, progress indicator across steps.

### Not built

Skip-to-end · email/password fallback · profile photo **upload** (needs Supabase Storage, a sync
concern → Phase 8; Google's photo URL is used as-is) · account deletion · profile editing after
onboarding.

---

## 3. Scope

### Files

| Path | Responsibility |
|---|---|
| `lib/shared/models/spotly_user.dart` | Pure-Dart user model |
| `lib/shared/repositories/auth_repository.dart` | Interface |
| `lib/core/auth/supabase_auth_repository.dart` | Supabase implementation |
| `lib/core/auth/first_signin_handover.dart` | User row + animal reassignment |
| `lib/features/auth/auth_providers.dart` | Riverpod wiring |
| `lib/features/auth/screens/*.dart` | Six onboarding screens |
| `lib/navigation/app_router.dart` | *modified* — redirect + onboarding routes |
| `lib/main.dart` | *modified* — `Supabase.initialize()` |
| `lib/shared/repositories/onboarding_state_repository.dart` | Interface for the completion flag |
| `lib/core/onboarding/prefs_onboarding_state.dart` | `shared_preferences` implementation |
| `test/architecture_test.dart` | *modified, Task 1* — **add** `package:shared_preferences` to bans |
| `test/fakes/fake_auth_repository.dart` | Hand-written fake |
| `test/fakes/fake_onboarding_state.dart` | In-memory fake for the flag |

**Two new dependencies: `supabase_flutter` and `shared_preferences`.** The second was added during
spec self-review — see §2 for why the onboarding flag could not live in Drift. Still no
`permission_handler`: location uses the existing `geolocator`, and camera permission is deferred.

### Tasks — six

1. `SpotlyUser` + `AuthRepository` + `OnboardingStateRepository` + fakes + contract tests, and the
   guard's banned-list addition
2. `SupabaseAuthRepository` + Google OAuth + session restore
3. First-sign-in handover, idempotent
4. Onboarding screens: splash → welcome → sign-in
5. Permission + profile screens, onboarding-complete flag
6. Router redirect wiring + emulator integration

### Definition of done

1. Cold launch, no session → Splash → Welcome → Sign in
2. "Continue with Google" completes a real OAuth flow, returns a real user
3. First sign-in creates the local user row **and** reassigns the 30 seeded animals
4. Signing in twice does not duplicate or re-reassign — proven by test
5. Permission and profile screens work; onboarding never reappears
6. Kill and relaunch → session restored → lands on Explore
7. Sign out → bounced to `/signin`
8. `flutter analyze` clean · all tests green · **no existing guard ban removed or weakened** — the
   Task 1 addition above is the only permitted change to `test/architecture_test.dart`
9. No file under `lib/features/` imports `package:supabase` or `package:shared_preferences`
10. APK builds, installs and runs on the emulator

---

## 4. External dependencies — blocking Task 2 only

These require console work in the user's own accounts and cannot be done by an agent:

1. **Supabase project URL + anon/publishable key.** Both are safe in client code. The
   `service_role` key must never enter the repo.
2. **Google Cloud OAuth 2.0 client ID (Android)**, created in a Google Cloud project.
3. **The app's SHA-1 signing fingerprint**, registered against that client ID. Generatable locally.
4. That client ID configured in **Supabase → Authentication → Providers → Google**.

**Cost: $0.** Google Sign-In and OAuth client IDs are free and require no billing account. Only
non-sensitive `email`/`profile` scopes are requested, so no consent-screen verification is needed.

Tasks 1 and 3–6 build and test against the fake without any of this. **Only Task 2 is blocked.**

---

## 5. Known risk

Google OAuth on Android is the fiddliest part of this phase and fails in ways that look identical:
wrong SHA-1, debug-vs-release keystore mismatch, missing redirect URL. It is environment
configuration rather than code, so no amount of architecture prevents it. Expect friction there and
nowhere else.

---

## 6. Process record

Ran through the Superpowers brainstorming skill, architectural path. Clarifying questions were asked
**one at a time** this cycle — a correction from Phase 0, where four were fired at once against the
skill's explicit instruction. Three approaches were proposed for the user-record question; Approach
A was chosen. Sections 1–3 were each presented and approved individually.
