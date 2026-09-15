# Spotly Phase 9 — Duolingo-grade UX

**Goal:** Make Spotly feel like an app someone opens for pleasure, not a database with screens on it.

**Brief, verbatim:** "I NEED A KIND A DULOINGO KIND USER EXP AND MODERN APP."

**Numbered 9, not 8.** The PRD's roadmap reserves Phase 8 for sync and the offline queue, and
seven earlier specs already say "Phase 8" meaning exactly that — Phase 6's, for instance, warns
that "Phase 8 must never upload invented people to Supabase." This work is the PRD's Phase 9,
Polish. It was drafted as 8 by mistake and renumbered before any of it merged.

## §1 What "Duolingo UX" actually means

Duolingo is not a colour palette. Stripped of its mascot, the things that make it feel the way
it feels are mechanical and copyable:

| Mechanism | What it does | Spotly's version |
|---|---|---|
| **Press depth** | Every button has a solid lower lip and physically compresses under the thumb | `SpotlyButton`, app-wide |
| **Immediate reward** | The moment you succeed, the screen celebrates before it moves on | Badge unlock takes over the screen |
| **Visible progress** | Never a bare number; always a number filling toward something | Count-up stats, progress rings |
| **One action per screen** | The primary action is the largest thing you can see | Audit every screen for two competing CTAs |
| **Motion as feedback** | Nothing appears, everything arrives | Staggered entrances, 22ms apart |
| **Second person** | "You earned", not "Badge earned" | Copy pass |

The trap is copying the *look* — green, rounded, chunky — and none of the mechanics. That produces
a Duolingo-coloured app that still feels inert. This phase implements the mechanics.

## §2 Non-goals

- **No mascot.** A character needs an illustrator and a personality, and a bad one is worse than
  none. The animals the user photographs are the characters.
- **No streaks, no daily goal, no lives.** Duolingo's retention mechanics are built for a habit
  the app *assigns*. Spotly's discoveries depend on what walks past you, and punishing someone for
  a day when no animal appeared would be hostile. Progress here is cumulative, never expiring.
- **No sound.** An app used outdoors near animals should not make noise. Haptics only.
- **No new palette.** `.tastemaker/style-lock.md` is settled and measured. This phase spends its
  budget on motion and mechanics, not colour.

## §3 The press-depth button

The single highest-leverage change, because it touches every screen.

```
resting                     pressed
┌──────────────────┐        ┌──────────────────┐
│                  │        │░░░░░░░░░░░░░░░░░░│  ← 4px of lip, now above
│   Find animals   │  52px  │   Find animals   │
│                  │        │                  │
├──────────────────┤        └──────────────────┘
│░░░░░░░░░░░░░░░░░░│  4px
└──────────────────┘
```

Total height is constant at 56. The face moves down 4px; the lip does not move. The lip is the
face darkened 25% toward black, so it reads as the same object in shadow rather than a second
colour.

Variants: `primary` (green), `neutral` (surface + border), `danger` (injured red).

- Press duration **70ms**, `Curves.easeOut`. Fast enough to feel like contact, not animation.
- `HapticFeedback.lightImpact` on press down, not on release: the feedback belongs to the moment
  of contact.
- Disabled renders with no lip at all. A dead button should not look pressable.

## §4 The celebration

Earning a badge is currently a row quietly changing state on a screen you might not be looking at.
§21 already sends a notification; the app itself says nothing.

When a badge unlocks while you are in the app, the screen takes it over: the badge scales in over a
dimmed ground, confetti falls in the rarity colour, one haptic, and a single button to dismiss.
It is the only moment in Spotly that interrupts, which is what makes it worth interrupting for.

Dismissable by tap anywhere, not only the button: a celebration you cannot skip is a nuisance the
second time.

## §5 The deck

`DiscoveriesScreen` renders shelves of circles. It becomes the approved comp: stacked cards with
tier colour on the peeking edges, category chips, a species index.

## §6 Debt this phase clears

- **21 files still name `AppColors.background` and `AppColors.ink`**, the light-era aliases. They
  compile because the aliases point at the dark tokens, which is exactly the problem: nobody has
  had to look at those screens. The aliases are deleted, which forces every one of them open.
- **Two `circular(999)` pills** remain, against the style lock.

## §7 Definition of done

1. Every `FilledButton` in `lib/features` is a `SpotlyButton`.
2. `AppColors.background` and `AppColors.ink` no longer exist.
3. No `circular(999)` anywhere in `lib/`.
4. Earning a badge in-app plays the celebration exactly once per badge.
5. The celebration never fires for a friend's badge — the Phase 7 trap, in a second place.
6. Discoveries renders the deck.
7. Stats count up on entry and are correct at rest.
8. Every list entrance staggers, and all of it is off under `disableAnimations`.
9. `flutter analyze` clean, every test green, mutation-checked where a rule can be deleted.
10. Verified on a device.
