# Spotly — Phase 4: Animal Profiles — Design

**Date:** 2026-09-05
**Status:** Approved (Sections 1–3)
**Source of truth:** `Spotly_Complete_PRD.docx` — this refines it, never contradicts it.
**Builds on:** Phase 0 (foundation, map), 1 (auth), 2 (tiles), 3 (capture)
**Scope:** PRD Phase 4 — persistent animal profile, sightings, timeline, last seen, confirmation.

---

## 0. The finding that shapes this phase

Read off the device before designing anything:

```
animals: 31    claimed sightings: 100    actual sighting rows: 1    users: 1
```

The Phase 0 seed wrote 30 animals with a `sightingCount` of 1–6 and **never wrote a single
sighting**. The only real sighting row is Bruno's, from Phase 3.

Phase 4 is the phase that *reads* sightings. Untouched, it would ship:

- 30 of 31 animals with an **empty timeline** beneath a profile claiming "5 sightings"
- §12's **"Discoverers: 4"** against a database containing one user
- §12's community observations (🟢 8 · 🟡 2 · 🔴 1) with nothing to aggregate

The PRD's profile describes a community that does not exist yet, because sync is Phase 8.

---

## 1. Decisions taken during brainstorming

| Question | Decision | Why |
|---|---|---|
| The seed's 99 phantom sightings | **Backfill sightings and invented discoverers** | The timeline and observation counts are the phase; with one user there is otherwise nothing to show |
| How the profile is presented | **A full-screen collectible card** | The user's direction: like tapping a badge in a collection, opening a Pokémon-GO-style detail |
| Photo required to confirm a sighting? | **No** | §17 says a sighting *can* include one. A confirmation should take five seconds, or people stop confirming |

---

## 2. The animal card

Tapping a marker keeps today's quick sheet for glancing while panning. Tapping through opens a
**full-screen card** — the animal as a collectible, not a database record.

```
╭─────────────────────────────╮
│   ░░░  rarity-tinted glow  ░░░
│      ┌───────────────┐      │
│      │   the photo   │      │   ringed in tier colour
│      └───────────────┘      │
│          BRUNO              │
│         Street Dog          │
│        ◆ COMMON ◆           │
├─────────────────────────────┤
│   7        4        Aug 23  │   sightings · discoverers · first
├─────────────────────────────┤
│  Characteristics            │
│  • Brown coat  • Bent ear   │
├─────────────────────────────┤
│  🟢 8   🟡 2   🔴 1          │
├─────────────────────────────┤
│  BRUNO'S JOURNEY            │
│  Aug 23 — Krishna found     │
│     ↓                       │
│  Aug 25 — Arun spotted      │
├─────────────────────────────┤
│     [ I Found Bruno ]       │
╰─────────────────────────────╯
```

### Rarity is the card's identity

Phase 0 specified escalating treatment per tier. This is where it finally pays off — so far rarity
has only been a coloured ring.

| Tier | Treatment |
|---|---|
| Common · Uncommon | Flat tinted header |
| Rare | Subtle glow behind the photo |
| Epic | Glow plus a few sparkles |
| Legendary | Animated shimmer across the header |

A legendary loris should feel different from a street dog **before you read a word**.

### One screen, two entry points

- **Now:** marker → sheet → *View profile*
- **Phase 5:** the Discoveries grid — a wall of these cards, which is the badge-collection feel

Built as a standalone route keyed by animal id, so Phase 5 gets it for free.

### What the card must not become

Not a settings page with a photo on top. The stats, the tier badge and the journey are the content.
If a later phase needs editing or reporting, that is a sheet *over* the card, never fields *in* it.

---

## 3. The data

### The backfill

Four invented discoverers — Arun, Priya, Rahul, Meera — plus sighting rows for every seeded animal,
generated deterministically from Phase 0's existing seed so runs stay reproducible.

Each seeded animal gets exactly `sightingCount` rows: the first attributed to its creator, the rest
spread across the invented users over preceding weeks, each carrying a health observation weighted
toward healthy.

**Every seeded row is marked as seed data**, and a `sync_state` entry records the backfill — the
same shape as Phase 1's handover. Phase 8 must never upload invented people to Supabase. Preventing
that now is far cheaper than unpicking it later.

### The ordering trap this backfill walks into

Found in spec self-review, by reading `first_signin_handover.dart` rather than trusting the design
docs.

`seedIfEmpty` runs in `main()` **before anyone signs in**, so its rows are attributed to the
placeholder owner `'u1'`. Phase 1's handover then reassigns ownership on first sign-in — but it
updates **`animals.createdBy` only**. It never touches `sightings`.

So the sequence would be:

```
startup      backfill writes sightings.userId = 'u1'
first login  handover rewrites animals.createdBy -> real user
             sightings.userId stays 'u1'          <-- a user row that never existed
```

The card's "first discovered by" would resolve to nothing, and "discoverers" would count a phantom.

**Task 2 therefore extends the handover to reassign `sightings.userId` from `'u1'` alongside
`animals.createdBy`.** That is what the handover was always for — making seeded data belong to the
first real user — and sightings are seeded data now too. Phase 1's idempotency tests must keep
passing, and gain one for the new column.

### `sightingCount` becomes derived

The column already lied once: 100 claimed against 1 real. Backfilling makes them agree *today*, and
they drift again the first time someone confirms a sighting.

So the count is computed from the `sightings` table. `Animal.sightingCount` keeps its place on the
model — it is read in five sites, including the detail sheet's singular/plural label and its test —
but its **source** changes: `_toModel` counts rows instead of reading the column, and `publish`
stops writing it. The column stays in the schema, unread, rather than forcing a migration for a
value nothing consults.

One source of truth; the number cannot be wrong again.

**The honest cost:** `nearby()` counts rows per animal instead of reading a column. At 31 animals
that is nothing; at 10,000 it needs an index or a materialised count. Recorded so a later phase
knows why it is shaped this way instead of rediscovering it under load.

### What the card asks the database

| Card element | Query |
|---|---|
| Journey | `sightings` for the animal, ordered by `observedAt` |
| Sightings · Discoverers | `count(*)` · `count(distinct userId)` |
| First spotted · by whom | earliest row |
| 🟢 8 · 🟡 2 · 🔴 1 | `count` grouped by `healthObservation` |

These belong on `AnimalRepository` as a single `profile(animalId)` returning one object — not four
provider round-trips, and no Drift leaking into the card.

### "I Found This" — §13's confirmation

```
open animal → "I found this animal" → "Is this Bruno?"
                                        ├─ Yes → new sighting
                                        └─ No  → capture a new animal
```

**No photograph required.** §17 says a sighting *can* include one — permissive, not mandatory.
Requiring one would make this a second capture flow, and confirmations would stop happening.

**An observation is required**, for the same reason Phase 3 required one: §32's aggregate community
health data is the point, and this card's own 🟢/🟡/🔴 counts are what it feeds.

**Stated plainly:** with one real user you will be confirming your own animals. The write path is
genuinely multi-user; the data will not be until Phase 8.

### Characteristics: bullets from the note

§12 wants "• Brown coat • White chest • Bent left ear". Phase 3 captured one free-text field, hinted
as *"brown coat, bent left ear, blue collar"*.

The card **splits that note on commas** into bullets. It reads exactly as §12 shows, from data that
already exists.

`animal_characteristics` — whose `type`/`value` shape suggests `coat: brown` — stays unused.
Building a typed characteristic editor to satisfy a display format would be inventing a feature the
PRD has not asked for.

---

## 4. Scope

### Files

| Path | |
|---|---|
| `lib/shared/models/animal_profile.dart` | *create* |
| `lib/shared/repositories/animal_repository.dart` | *modify* — `profile()`, `confirmSighting()` |
| `lib/core/database/drift_animal_repository.dart` | *modify* — implement both; derive the count |
| `lib/core/database/seed_data.dart` | *modify* — backfill |
| `lib/core/auth/first_signin_handover.dart` | *modify, Task 2* — also reassign `sightings.userId` |
| `lib/features/animal/animal_card_screen.dart` | *create* |
| `lib/features/animal/widgets/rarity_header.dart` | *create* |
| `lib/features/animal/widgets/journey_timeline.dart` | *create* |
| `lib/features/animal/widgets/observation_bars.dart` | *create* |
| `lib/features/animal/widgets/confirm_sighting_sheet.dart` | *create* |
| `lib/features/animal/animal_providers.dart` | *create* |
| `lib/features/explore/widgets/animal_detail_sheet.dart` | *modify* — "View profile" |
| `lib/navigation/app_router.dart` | *modify* — `/animal/:id` |

Four test files: profile aggregates, the backfill, the card's §12 elements, the confirmation path.

**No new dependencies.** The shimmer is a `Tween`, not a package.

### Tasks — six

1. `AnimalProfile` + `profile()` + derived count + fakes
2. The seed backfill, marked as seed, plus extending the handover to reassign sightings
3. The card: rarity header, stats, characteristics
4. Journey timeline and observation bars
5. "I Found This" confirmation
6. Device verification

### Definition of done

1. Marker → sheet → **View profile** opens the card
2. Name, species, and a rarity badge whose treatment escalates by tier
3. Stats row: sightings · discoverers · first spotted
4. Characteristics render as bullets
5. Community observations show a count per §14 state
6. Journey lists sightings oldest → newest with observer names
7. **"I Found This" → "Is this Bruno?" → Yes writes a sighting; No goes to capture**
8. A confirmation appears in the journey and updates the counts **without a restart**
9. **No animal shows a sightings count that disagrees with its own journey**
10. Seeded sightings are marked as seed, so Phase 8 cannot upload invented people
11. No file under `lib/features/` imports Drift
12. `flutter analyze` clean · tests green · no guard ban weakened · APK builds

Items 9 and 10 are the ones that matter. The rest is the card looking right.

### Not in this phase

Share (Phase 6) · Report (Phase 8) · duplicate flagging · editing an animal · the Discoveries grid
these cards will sit in (Phase 5) · photos on confirmations.

---

## 5. Risks

| Risk | Assessment |
|---|---|
| **The legendary shimmer** | An always-running animation on a screen left open is how a phone gets warm. Bounded: ticker disposed with the route, paused when backgrounded. Watched during device verification, not assumed |
| **"Discoverers: 4" only ever appears on seeded animals** | Correct, not broken — there is one real user, so your own captures show 1. Worth expecting before seeing it |
| Deriving the count costs a query per animal | Negligible at 31, needs an index at scale. Written down rather than rediscovered under load |
| Backfilled people could reach Supabase | The reason every seeded row is marked and recorded in `sync_state` before Phase 8 exists |
| The handover change touches Phase 1 code | `first_signin_handover.dart` is covered by five tests including a mutation-checked idempotency case. Extending it must leave those green, which is the point of having had them |

---

## 6. Process record

Ran the Superpowers brainstorming skill, architectural path. The seed-data inconsistency was found
by querying the device before designing, not by reading the docs — the same move that made Phase 3's
plan correct.

Section 1 was presented as three options for how to show the profile; the user rejected all three
and specified a collectible card opening from a badge-style collection, which is a better fit than
anything offered and is what §2 now describes. Sections 2 and 3 were presented and approved
individually.

---

## 7. Device verification record

**2026-09-05 · emulator-5554 · Android 16 (API 36) · debug APK · app data cleared first**

Clearing app data first is load-bearing. `seedIfEmpty` returns early when animals
already exist, so an upgraded install would never write the backfill — and the timeline
would look empty for reasons that have nothing to do with the code.

### What the database says

The app's database is at `app_flutter/spotly.sqlite`, **not** `databases/spotly.sqlite`
as the plan assumed. Corrected here so the next phase does not repeat the search.

```
animals=30    sightings=99    users=4
```

| Check | Query | Result |
|---|---|---|
| **DoD 9** — no animal with an empty journey | `left join sightings ... having count(s.id)=0` | **no rows** ✅ |
| **DoD 10** — every sighting marked | `count(*) where id not like 'seed-%' and not like 'sig-%'` | **0** ✅ |
| The retired column | `sum(sighting_count)` vs `count(*) from sightings` | **0 vs 99** ✅ |

That last row is the phase in one line. Before: 100 claimed against 1 real. Now: the
column is written by nothing and read by nothing, and 99 real rows carry the truth.

### What the data looks like

Bruno (`a1`) — 5 sightings, 5 distinct discoverers, three days apart:

```
seed-sig-a1-0  u1             2026-08-07  healthy
seed-sig-a1-1  seed-u-priya   2026-08-10  healthy
seed-sig-a1-2  seed-u-meera   2026-08-13  injured
seed-sig-a1-3  seed-u-rahul   2026-08-16  injured
seed-sig-a1-4  seed-u-arun    2026-08-19  healthy
```

- Journey lengths spread 1–6 across the 30 animals (7·6·2·5·6·4)
- Health weighted toward healthy as intended: 60 healthy · 16 needsAttention · 13 injured · 10 notSure
- No animal has two sightings sharing a timestamp — the timeline reads as a history
- `sync_state` holds `seed_backfill`
- All four invented discoverers present as user rows

### Startup jank

`Choreographer: Skipped 248 / 112 / 162 frames` during launch. Debug build, no AOT
compilation, on an emulator — the same profile Phase 3 recorded, not a Phase 4
regression. Worth re-checking in a profile build before release.

`dumpsys gfxinfo` still cannot measure Impeller, so frames are judged by the absence of
sustained Choreographer warnings rather than a number.

### The UI, verified on device

Signed in as a real Google account; the handover then ran for real.

| Checked | Result |
|---|---|
| Handover on device | **0 sightings left on `u1`**, `seed_handover` recorded, real user row created |
| Marker → sheet → **View profile** | opens the card |
| Stats row | Bubbles 2 · 2 · 17 Aug — the derived count, matching its journey |
| Characteristics | rendered as bullets from the discovery note |
| Observation bars | all four states, disclaimer verbatim beneath |
| Journey | oldest first, `found` for the first entry and `spotted` after |
| **"17 Aug — Gopala Krishnan R found Bubbles"** | the ordering-trap fix, visible on screen |
| Confirm disabled without an observation | greyed out until a chip is picked |
| Confirmation updates the card | bar moved to **Visible injury 1**, third journey entry appeared, no restart |
| Survives kill-and-reopen | yes |
| **No** → capture | lands on the capture camera, writes nothing |
| Single-entry journey | one dot, no dangling rail |
| Rarity escalation | common flat green vs **rare purple glow** — reads instantly |

### Two defects device verification found, both fixed

**1. A confirmation took over thirty seconds.**

`locationService.current()` waits for a GPS fix. The `?? defaultCentre` fallback only ever
caught a *null* — never a call that simply had not returned. The sheet sat on a spinner
the whole time, against a spec that says a confirmation should take five seconds.

Now bounded to a 4s timeout. On no fix it reuses **the animal's own approximate point**
rather than the city centre — and without re-fuzzing it, which would walk the animal a
further 150m from the truth on every confirmation. Re-measured on device: **4.2s**, and
the written row's coordinates equal the animal's exactly.

**2. The back arrow sat on top of the content.**

`extendBodyBehindAppBar` with a transparent `AppBar` keeps the arrow pinned, so scrolling
put it on top of "COMMUNITY OBSERVATIONS". The button now lives inside the header and
scrolls away with it, positioned from the real status-bar inset rather than a hard-coded
72px. Re-checked on device: gone.

Both fixes are covered by new tests, and both were mutation-checked. The first attempt at
the timeout test **passed with the timeout removed** — `pumpAndSettle` kept advancing the
fake clock past the delay it was meant to prove. Replaced with bounded `pump` calls; both
tests now fail without the fix.

### Not verified, and why

**The legendary shimmer has never rendered.** The seed picks species at random and drew
no legendary in 30 animals — the spread is 12 common · 9 uncommon · 9 rare, with **zero
epic and zero legendary**. The most expensive visual treatment in the phase is therefore
unreachable in the app as it ships, and its CPU cost is unmeasured.

That is a seed problem, not a card problem: Phase 0's rarity ladder cannot be seen if its
top two rungs never appear. Worth fixing in Phase 5, whose Discoveries grid is where
rarity is meant to pay off — either by guaranteeing one animal per tier, or by weighting
the draw.

**`dumpsys gfxinfo` still cannot measure Impeller**, so frame health is judged by the
absence of sustained Choreographer warnings rather than a number. Launch-time warnings
(248/112/162 skipped frames) are a debug build with no AOT on an emulator — the same
profile Phase 3 recorded.

**Phase 3's capture flow has the same unbounded location call** that defect 1 fixed here.
Not changed: it is out of this phase's scope, and capture at least has an obvious reason
to wait. Flagged for a follow-up.
