# Spotly Phase 8 — Duolingo-grade UX: Implementation Plan

**Spec:** `docs/superpowers/specs/2026-09-15-spotly-phase8-duolingo-ux-design.md`

**Architecture:** One new shared widget package (`lib/shared/widgets/`) holding the button and the
motion primitives, because they are used by every feature and belong to none. The celebration is a
feature (`lib/features/discoveries/`) because it depends on `EarnedBadge`.

## Global constraints

- `AppColors` only, never a literal `Color(0x...)`.
- Radii from the style lock: 9 / 12 / 14 / 22. Never 999.
- Type floor 12px.
- Everything that moves checks `MediaQuery.disableAnimationsOf` and is still *correct* when off —
  a count-up that never runs must show the final number, not zero.
- The guard may only be strengthened.
- Builds need `PUB_CACHE=C:\Users\Admin\dev-sdks\pub-cache` and
  `JAVA_HOME=C:\Users\Admin\dev-sdks\jdk-21.0.12.1+1`.

---

## Task 1: The press-depth button

**Files:** create `lib/shared/widgets/spotly_button.dart`, `test/spotly_button_test.dart`.

The mechanic from §3: constant total height, face translates 4px down, lip stays.

Tests, each of which must be able to fail:
1. renders its label and calls `onPressed`
2. a null `onPressed` renders disabled and no tap reaches through
3. pressing moves the face down and releasing restores it — measured geometrically
4. total height does not change between resting and pressed (the thing that makes it feel physical
   rather than like a layout shift)
5. the lip is darker than the face for every variant
6. the label clears 4.5:1 on its own face for every variant
7. disabled draws no lip

## Task 2: Delete the light-era aliases

**Files:** `lib/core/theme/app_colors.dart` and the 21 files naming `background` / `ink`.

Not a rename-in-place: each file is opened and the token chosen for what it is. `background` is
sometimes the page ground (`bg`) and sometimes a raised surface (`surface`); `ink` is sometimes body
text (`text`) and sometimes a muted label (`muted`). A blind substitution would keep the app
compiling and leave the hierarchy flat, which is the same failure as never looking.

Also clears the two `circular(999)` pills.

Done when `grep -r "AppColors.background\|AppColors.ink\|circular(999)" lib/` is empty and the
aliases are gone from `app_colors.dart`.

## Task 3: Motion primitives

**Files:** create `lib/shared/widgets/motion.dart`, `test/motion_test.dart`.

- `StaggeredList` — children arrive 22ms apart, 180ms fade + 8px rise.
- `CountUp` — an int animating from 0 to its value over 600ms, `Curves.easeOutCubic`.

Both must render the **final** state immediately when animations are disabled. The test that
matters is not "it animates" but "with animations off, the number is right" — a count-up that
shows 0 forever on an accessibility setting is a data bug, not a motion bug.

## Task 4: The celebration

**Files:** create `lib/features/discoveries/widgets/badge_celebration.dart`,
`test/badge_celebration_test.dart`; modify `milestone_watcher.dart` and `collection_providers.dart`.

The watcher already knows exactly when a badge becomes newly earned, and already refuses to fire for
a friend. It gains a second output: a stream the app can listen to. Same rule, same guard, so the
notification and the celebration cannot disagree about what just happened.

Tests: fires once per badge; never for a friend's; dismisses on tap anywhere; the queue drains in
order when two unlock together.

## Task 5: The deck

**Files:** rewrite `lib/features/discoveries/discoveries_screen.dart` and `species_shelf.dart`.

The approved comp: stacked cards with tier colour on the peeking edges, category chips, stat pills,
the species index.

## Task 6: Buttons everywhere

Replace every `FilledButton` / `ElevatedButton` in `lib/features` with `SpotlyButton`. An
architecture test asserts none come back, the same shape as the vendor-import guard.

## Task 7: Device verification

Build, install, and walk: a cold start, each tab, a button press, the deck, the celebration, and
the whole thing with "Remove animations" on in developer options.
