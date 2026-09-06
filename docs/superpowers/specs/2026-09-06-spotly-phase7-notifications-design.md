# Spotly — Phase 7: Notifications — Design

**Date:** 2026-09-06
**Status:** Approved (Sections 1–3)
**Source of truth:** `Spotly_Complete_PRD.docx` — this refines it, never contradicts it.
**Builds on:** Phase 0–6
**Scope:** PRD Phase 7 — nearby, friend discovery, sighting confirmation, milestones.

---

## 0. What the device said before anything was designed

```
user_badges                    3 rows -- and two of them are Arun's
sightings by anyone but me     0
Profile tab                    still the Phase 0 placeholder
signOut()                      declared on AuthRepository, called by nothing
```

Four findings, each of which changed the design.

**Only badge milestones can fire without a server.** §21 asks for four notifications:

| §21 asks for | Possible now |
|---|---|
| Discovery milestones / badges | ✅ Phase 5 already stores `earnedAt` — the hook was built for this |
| Nearby animal discovery | ⚠️ needs OS geofencing and background location |
| Friend discovery nearby | ❌ friends are seeded and never discover anything new |
| Sighting confirmation | ❌ `sightings by others = 0`; nobody exists to confirm |

**Viewing a friend's guide writes badge rows on their behalf.** `user_badges` holds
`seed-u-arun:b-first-spot` and `seed-u-arun:b-rare-find`, stamped when Phase 6 opened Arun's
field guide. That is correct — badges belong to a person, and Phase 5 writes the date on first
evaluation — but it means a naive "notify when a badge unlocks" would tell you **you** earned
something while you were browsing someone else's collection.

**`signOut` has been unreachable since Phase 1.** It exists on `AuthRepository` and no screen
calls it. Profile is where it belongs.

**Both packages resolve** — checked before designing, not after.

---

## 1. Decisions taken during brainstorming

| Question | Decision | Why |
|---|---|---|
| Which of §21's four to build | **Milestones and nearby, via OS geofencing** | The two that can genuinely fire. The other two need Phase 8's sync |
| Which animals get a geofence | **Friends' animals you have not confirmed** | The smallest set that produces a useful nudge, and every alert has one clear action |
| When to ask for background location | **When the switch is turned on** | §22's "request permissions only when required", applied literally |
| How much of Profile to build | **The whole tab, per the sitemap** | Statistics, badges, settings, privacy, notifications |

### The geofencing package, and why not the other one

`geofencing_api 2.0.0` and `native_geofence 1.3.1` both resolve. **`native_geofence`**, because
`geofencing_api` runs a persistent foreground service — which means a permanent notification in
the shade, and §21's own line is *"do not over-notify"*. A feature that adds a notification you
can never dismiss, in order to send you notifications, is self-defeating.

`native_geofence` hands the fences to the operating system. Nothing of ours runs until a
boundary is crossed.

`flutter_local_notifications 22.3.0` for the notifications themselves.

---

## 2. Notifications are scoped to you, always

The trap in §0 is the first thing the design has to close.

```
badge unlock detected  →  is this the signed-in user?  →  no  →  say nothing
                                                       →  yes →  notify
```

Evaluating a friend's badges is a read. It may write their unlock date — that is Phase 5's
design and it is right — but it may **never** produce a notification, because the achievement is
not yours.

This is a one-line rule and a two-line test, and without it the feature is actively wrong the
first time someone opens a friend's guide.

---

## 3. Nearby, via the operating system

### What gets a fence

Friends' animals you have not yet confirmed. In order:

1. animals whose `createdBy` is one of your friends
2. minus any you already have a sighting on
3. nearest first, capped well under Android's **100 geofences per app**

If you have no friends, there are no fences. The feature is invisible until you add someone,
which is honest: a nudge about a stranger's animal is not the feature §21 describes.

**Refreshed when the inputs change** — a friend added, an animal confirmed, the switch toggled.
Not on a timer: a fence that re-registers every few minutes is a background job pretending to be
a geofence.

### The permission

Background location is the heaviest thing Spotly will ever ask for, and on Android 10+ it is a
separate grant from foreground location that the user must choose deliberately.

- Nearby alerts **default to off**
- Turning the switch on is what triggers the request
- If it is refused, the switch goes back to off and says why — it does not sit on while doing
  nothing

A switch that reads "on" while silently failing is worse than one that reads "off".

### What a nearby notification says

> **Kiwi is nearby** — Arun found this one. Tap to see it.

Tapping opens `/animal/:id`. §22's line rides with it, as it does on the nearby prompt:
`Observe responsibly. Do not disturb animals.`

**No coordinates, and no distance.** The same rule Phase 6 established: positions are fuzzed
~150m, and a notification is not the place to start claiming precision the app does not have.

---

## 4. The Profile tab

Currently a Phase 0 placeholder. §21's "user-configurable" needs a home, and the sitemap says
Profile: *Statistics · Badges · Settings · Privacy · Notifications*.

```
╭─────────────────────────────╮
│      (photo)                │
│   Gopala Krishnan R         │
│   Spotting since Sep 2026   │
├─────────────────────────────┤
│    2        2       1       │  discovered · species · areas
├─────────────────────────────┤
│  BADGES                     │
│  ★ First Spot  ○ Collector  │
├─────────────────────────────┤
│  Notifications          ›   │
│  Privacy                ›   │
│  Sign out                   │
╰─────────────────────────────╯
```

### The badge wall moves rather than duplicates

The sitemap puts badges under Profile; Phase 5 put them in Discoveries. Showing them twice
means two screens that can disagree, which is the shape of bug Phases 4 and 5 spent eleven tasks
removing — even when both read the same provider, it is two places to change.

So the wall **moves off your own Discoveries tab**. Discoveries keeps the field guide — the
animals. Profile shows you.

**But a friend's guide keeps its wall**, and self-review is what caught why. Profile can only
ever show *your* badges. Removing the wall from every guide would delete the only way to see a
friend's achievements — a real loss, and not one the sitemap asks for. The same widget showing a
different person is not duplication; it is exactly what Phase 5's family provider was built for.

So the rule is about *whose* screen it is, not which screen:

```
your Discoveries    no wall — it lives on your Profile
your Profile        your wall
a friend's guide    their wall — there is nowhere else to see it
```

The statistics row reuses Phase 5's `CollectionStats` against `collectionSummaryProvider(me)`,
so the numbers cannot drift from the guide's.

### Sign out, finally reachable

Declared in Phase 1 and called by nothing since. It goes under Settings, with a confirmation —
signing out is not destructive, but on a device holding local-only discoveries it is alarming
enough to deserve one.

**Privacy** is a short static page: what Spotly stores, that locations are approximate, and
§22's responsible-observation line. Not a settings surface — there is nothing yet to configure
that is not already a permission.

---

## 5. Settings, and where preferences live

Four switches, one per §21 notification:

| Switch | State |
|---|---|
| Badge milestones | on by default — it costs nothing and fires rarely |
| Nearby animals | **off** by default; turning it on requests background location |
| Friend discoveries | off, disabled, "arrives with sync" |
| Sighting confirmations | off, disabled, "arrives with sync" |

The last two are shown disabled rather than hidden, for the same reason Phase 5 showed Friend
Finder locked: a feature that appears from nowhere two phases later is more confusing than one
that says what it is waiting for.

### Not in Drift

Preferences follow `OnboardingStateRepository` exactly: an interface in `shared/`, a
`shared_preferences` implementation in `core/`. Phase 1 wrote down why, and it still holds —

> *Deliberately NOT stored in Drift: this is device-local UI state that will never sync, and
> Phase 8's sync loop iterates `sync_state` to decide what to push.*

A notification preference is device-local by definition. Putting it in the database would make
it Phase 8's problem for no benefit.

---

## 6. Scope

### Files

| Path | |
|---|---|
| `lib/shared/repositories/notification_service.dart` | *create* — interface only |
| `lib/shared/repositories/notification_prefs.dart` | *create* — interface only |
| `lib/shared/repositories/geofence_service.dart` | *create* — interface only |
| `lib/core/notifications/local_notification_service.dart` | *create* |
| `lib/core/notifications/prefs_notification_prefs.dart` | *create* |
| `lib/core/notifications/native_geofence_service.dart` | *create* |
| `lib/shared/models/spotly_notification.dart` | *create* |
| `lib/features/notifications/notification_providers.dart` | *create* |
| `lib/features/notifications/notification_settings_screen.dart` | *create* |
| `lib/features/profile/profile_screen.dart` | *modify* — replaces the placeholder |
| `lib/features/profile/privacy_screen.dart` | *create* |
| `lib/features/discoveries/discoveries_screen.dart` | *modify* — the badge wall leaves |
| `lib/features/animal/animal_card_screen.dart` | *modify* — notify on unlock, scoped to me |
| `lib/navigation/app_router.dart` | *modify* — settings, privacy, notification deep link |
| `test/architecture_test.dart` | *modify* — ban both new packages |

**Two new dependencies:** `flutter_local_notifications 22.3.0`, `native_geofence 1.3.1`.

### Tasks — six

1. The three interfaces, their implementations, and the preference store
2. Badge milestones — scoped to the signed-in user
3. Geofences for friends' unconfirmed animals, and the permission on opt-in
4. The Profile tab: identity, statistics, the badge wall moved, sign out
5. Notification settings, and the two switches that say what they wait for
6. Device verification

### Definition of done

1. Profile shows your name, photo and when you started
2. Statistics match Discoveries exactly, because they read the same provider
3. The badge wall is on Profile, gone from **your own** Discoveries tab, and still on a friend's guide
4. Sign out works and asks first
5. Privacy carries §22's line verbatim
6. Four switches, two disabled with a reason
7. Preferences survive a restart
8. **A badge unlock notifies you, and viewing a friend's guide never does**
9. Turning Nearby on requests background location; refusing returns the switch to off
10. **No geofence is registered while the switch is off**
11. Fences cover friends' unconfirmed animals only, capped under 100
12. A nearby notification names the animal and its finder, carries §22's line, and opens the card
13. **No notification contains a coordinate or a distance**
14. No file under `lib/features/` imports either new package
15. `flutter analyze` clean · tests green · APK builds

Items 8, 10 and 13 are the ones that matter: notifying about someone else's achievement is
wrong, monitoring location the user declined is a breach, and a coordinate in a notification
undoes Phase 3's fuzzing.

### Not in this phase

Friend-discovery and sighting-confirmation notifications (Phase 8, with sync) · remote push ·
notification history · per-badge switches · editing your profile photo or name.

---

## 7. Risks

| Risk | Assessment |
|---|---|
| **Background location is a serious ask** | Default off, requested only on opt-in, and refusal returns the switch to off. The honest cost: most users will never turn it on, so the feature will rarely fire in practice |
| **Geofencing cannot be tested in a unit test** | The service goes behind an interface with a recording fake, so *what* Spotly asks for is fully tested. Whether the OS delivers is device verification's job, via `adb emu geo fix` |
| **The friend's-guide trap** | Already observed in real data before writing a line of code. Closed by scoping, and asserted by test |
| **Moving the badge wall** | Phase 5's tests assert badges render on Discoveries. The one about your own tab inverts; the one about a friend's guide stays. Self-review caught that removing it everywhere would delete the only way to see a friend's badges |
| **The emulator's ANRs** | Two occurred during Phase 6 verification under memory pressure. Geofence registration must not run on the main thread's critical path |

---

## 8. Process record

Three sections, presented and approved individually. The device was queried first, and produced
all four findings in §0 — including the friend's-guide trap, which is a genuine correctness bug
that would have shipped had the design been written from the PRD alone.

Both candidate geofencing packages were resolved with `pub add --dry-run` **before** the options
were offered. `geofencing_api` was rejected on a design ground rather than a technical one: its
foreground service means a permanent notification, and §21 forbids over-notifying.

The user was told that background location is heavy, battery-costly and constrained by §22, and
chose to build it anyway; the design spends its effort on making that choice safe — default off,
permission on opt-in, no fences when off.
