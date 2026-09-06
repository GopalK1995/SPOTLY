# Spotly — Phase 6: Social — Design

**Date:** 2026-09-06
**Status:** Approved (Sections 1–3)
**Source of truth:** `Spotly_Complete_PRD.docx` — this refines it, never contradicts it.
**Builds on:** Phase 0–5
**Scope:** PRD Phase 6 — friends, friend discoveries, nearby discovery, share.

---

## 0. The constraint that shapes this phase

```
friends table rows          0
Supabase used for           authentication only -- one file, one class
sync                        Phase 8
users on device             5  (me + Arun, Priya, Rahul, Meera)
animals owned by those 4    30
```

**There is no backend.** `SupabaseAuthRepository` is the only file in the app permitted to
import `supabase_flutter`, and it does authentication and nothing else. There is no user
directory, no way to deliver an invite, and no server for two people to agree through.

So §16's four features split cleanly:

| §16 asks for | Possible now? |
|---|---|
| View friend discoveries | ✅ their 30 animals are real local rows |
| See nearby friend discoveries | ✅ same rows, filtered by distance |
| Find and confirm a friend's animal | ✅ Phase 4 already built confirmation |
| **Add friends** | ❌ needs a server |

Three of four run on data that already exists. Only *adding* is blocked.

---

## 1. Decisions taken during brainstorming

| Question | Decision | Why |
|---|---|---|
| What "add a friend" can mean | **Befriend the seeded discoverers** | Their animals are real rows, so three of §16's four features work on genuine data instead of mockups |
| Distance on a nearby card | **Coarse buckets** | A metre count derived from a deliberately fuzzed point is a precision the app does not have |
| What a share sends | **A rendered image plus text** | §23 says "card"; plain text in a chat looks like nothing, an image alone leaves nothing to read |
| What the Friends tab is | **People, then their animals** | §16 forbids a feed. A list you tap into is deliberate; a chronological stream is the thing being ruled out |

---

## 2. Friends you can actually have

Arun, Priya, Rahul and Meera become people you can add. Adding writes a `friends` row
locally and nothing else — no request, no acceptance, because there is nobody to accept.

### Why this is honest rather than a mockup

The four are not props. They own 30 animals, they appear by name in every animal card's
journey, and they have since Phase 4's backfill. Befriending them turns data that is
already on screen into data you can navigate. What is *not* real is the friendship, and the
UI says so once rather than pretending otherwise.

**The screen states the limit plainly:** adding a real person arrives with sync in Phase 8.
One line, not an apology on every screen.

### Three things self-review turned up

**`friends.status` is NOT NULL.** The table has required a status since Phase 0 and nothing
has ever written one. Phase 6 writes `'accepted'`, because there is no request to be
pending — and leaves the column meaning what a real implementation will need it to mean,
rather than inventing a third value now.

**There is no repository that can list people.** The Friends tab must show who is available
to add, which means reading the `users` table, and nothing does. `FriendRepository` owns
that: friends, and people you could befriend, from one place.

**`_metres` is private to `DriftAnimalRepository`.** The nearby prompt needs the same
haversine, and a second copy is a second thing to get wrong. `distance_bucket.dart` owns
the calculation, and the repository is refactored to call it — one implementation, used
twice.

### Nothing new marks these rows

A friendship is unsyncable exactly when `friend_user_id` starts with `seed-u-`. That is
already true of the row; a second stored flag saying the same thing is the shape of bug
Phases 4 and 5 spent eleven tasks removing.

```
syncable(friendship) = !friendship.friendUserId.startsWith('seed-u-')
```

Derived, not stored. Phase 8 gets a one-line filter and no migration.

---

## 3. The Friends tab

```
╭─────────────────────────────╮
│  NEARBY                     │
│  🐦 Kiwi · found by Arun    │
│     A few minutes away      │
│                    [ Find ] │
├─────────────────────────────┤
│  FRIENDS                    │
│  ◯ Arun          8 animals  │
│  ◯ Priya         8 animals  │
│  ◯ Rahul         7 animals  │
├─────────────────────────────┤
│  PEOPLE YOU CAN ADD         │
│  ◯ Meera            [ Add ] │
╰─────────────────────────────╯
```

Tapping a friend opens **their field guide** — Phase 5's collection screen, showing what
they discovered.

### The Phase 5 claim, checked

Phase 5 wrote this on `CollectionRepository`:

> *Scoped by user id rather than reading an ambient "current user", so the repository stays
> testable and Phase 6 can show a friend's collection without a second method.*

**Half right, and worth being precise about.** The repository is exactly right —
`summary(String userId)` needs no new method. But `collectionSummaryProvider` hardcodes
`currentUser`, and `DiscoveriesScreen` reads that provider. So the reuse costs a small
refactor: the provider becomes a family keyed by user id, and the screen takes an optional
one, defaulting to you.

A design note that was 80% accurate is more useful recorded honestly than quietly enjoyed.

### Not a feed

No chronological stream, no "Arun spotted Kiwi 2 days ago" list, no counts of anything
social. §16's line — *"social features exist to encourage real-world discovery"* — is the
test each element has to pass. The nearby prompt passes because it sends you outside. A
scrollable activity list does not.

---

## 4. Nearby, without lying about where

§14 shows *"About 250m away"*. Every animal's stored position is deliberately moved ~150m
by Phase 3's `approximate()`, and §22 requires that. A distance computed from it and shown
to the metre claims a precision the app does not have — and sends someone to the wrong
railing to look for a bird.

So distance is bucketed:

| True distance | Shown |
|---|---|
| under 300 m | **Right nearby** |
| 300 m – 1 km | **A few minutes away** |
| 1 – 5 km | **Under 5 km** |
| beyond | not shown at all |

The buckets are wider than the fuzzing, so the label stays true whichever way the point was
moved. That is the property that matters, and the one a test can assert.

**Find** centres the Explore map on the animal — the same `/animal/:id` and map the rest of
the app uses.

**§22's responsible-observation line** appears with the nearby prompt, verbatim:
`Observe responsibly. Do not disturb animals.` A feature whose whole purpose is sending
someone toward an animal is exactly where that belongs.

---

## 5. The share card

§23's layout, rendered offscreen to a PNG and handed to the platform sheet with a text
fallback attached:

```
      SPOTLY
      🐕 BRUNO
      Discovered by Krishna
      📍 Bengaluru
      7 sightings
      Discover life around you.
```

- **Image plus text**, so a recipient gets something either way
- **Rendered from a widget** via `RepaintBoundary`, so it uses the same palette and type as the app rather than a second design that drifts
- **The animal's photo, not §23's emoji.** `Species.icon` holds `'dog'`, `'cat'` — names, not emoji, and inventing a name-to-emoji map to satisfy a mockup would be a second source of truth for how a species looks. The photo is what the app already has and is better on a share card anyway
- **If the render fails, share the text** — a share that degrades beats a share that errors
- `share_plus 13.3.0`, verified resolvable **before** this was written

**What the card must not contain:** coordinates, a map crop, or anything finer than the
locality already stored on the animal. §22 forbids exposing where someone lives, and a
share card is the one artefact that leaves the device.

`Discovered by` names the animal's creator, which after Phase 5 is usually a seeded
discoverer rather than the person sharing. That is correct and is what §23's own example
shows.

---

## 6. Friend Finder, unlocked

Phase 5 shipped this badge hardcoded `(0, 10, locked)` because friends did not exist.
Phase 6 unlocks it and gives it a real criterion:

```
progress = sightings I recorded on animals owned by my friends
```

Reachable: four friends own 30 animals between them, and confirming is a five-second flow
from Phase 4. It is the first badge that requires another person's data, which is the point
of putting it in this phase.

The badge's evaluation stays where Phase 5 put it — derived on read, with only the unlock
date stored.

---

## 7. Scope

### Files

| Path | |
|---|---|
| `lib/shared/models/friend.dart` | *create* |
| `lib/shared/repositories/friend_repository.dart` | *create* |
| `lib/core/database/drift_friend_repository.dart` | *create* |
| `lib/shared/repositories/share_service.dart` | *create* — interface only |
| `lib/core/share/platform_share_service.dart` | *create* — `share_plus` lives here |
| `lib/shared/utils/distance_bucket.dart` | *create* — bucketing **and** the haversine |
| `lib/core/database/drift_animal_repository.dart` | *modify* — drop its private `_metres` for the shared one |
| `lib/features/friends/friends_screen.dart` | *modify* — replaces the placeholder |
| `lib/features/friends/friend_providers.dart` | *create* |
| `lib/features/friends/widgets/nearby_prompt.dart` | *create* |
| `lib/features/friends/widgets/friend_row.dart` | *create* |
| `lib/features/discoveries/collection_providers.dart` | *modify* — family keyed by user id |
| `lib/features/discoveries/discoveries_screen.dart` | *modify* — optional user id |
| `lib/features/animal/animal_card_screen.dart` | *modify* — a Share action |
| `lib/features/animal/widgets/share_card.dart` | *create* — the rendered artwork |
| `lib/core/database/drift_collection_repository.dart` | *modify* — Friend Finder |
| `test/architecture_test.dart` | *modify* — ban `share_plus` under features |

**One new dependency:** `share_plus 13.3.0`.

### Tasks — six

1. `Friend` + repository (friends *and* addable people) + the syncable rule
2. The Friends tab: list, add, and the honest limit
3. A friend's field guide — the provider refactor Phase 5's note underestimated
4. Nearby: one shared haversine, bucketed distance, and §22's line
5. The share card: render, share, degrade to text
6. Device verification

### Definition of done

1. The Friends tab lists the four seeded discoverers, with those already added separated from those not
2. Adding a friend writes one row and shows them as a friend without a restart
3. Tapping a friend opens **their** field guide, showing their animals and not yours
4. A friend's guide reuses Phase 5's screen rather than a copy of it
5. Nearby shows a friend's animal with a **bucketed** distance, never a metre count
6. §22's responsible-observation line appears with the nearby prompt, verbatim
7. Find centres the map on that animal
8. Sharing an animal opens the platform sheet with an image **and** text
9. **A failed render still shares the text**
10. **No share artefact contains coordinates**
11. **Friend Finder counts confirmations on friends' animals and can be earned**
12. **A friendship with a `seed-u-` friend is derivably unsyncable, with nothing stored to say so**
13. No file under `lib/features/` imports Drift, geocoding or `share_plus`
14. `flutter analyze` clean · tests green · APK builds

Items 10 and 12 are the ones that matter. 10 is the only artefact in Spotly that leaves the
device; 12 is what stops Phase 8 uploading four people who do not exist.

### Not in this phase

Real friend requests, invites or acceptance (Phase 8, with sync) · notifications when a
friend discovers something (Phase 7) · a friend's profile beyond their field guide ·
removing a friend · blocking or reporting a person (§22's reporting is Phase 8).

---

## 8. Risks

| Risk | Assessment |
|---|---|
| **Befriending invented people reads as fake** | It is honest data with an invented relationship, and the screen says so once. The alternative — a convincing invite-code interface over nothing — would be worse |
| **The share card leaks a location** | The single highest-risk artefact in the app: it leaves the device. It carries the stored locality and nothing finer, and a test asserts no coordinate appears in either the text or the widget tree |
| **Offscreen rendering is fiddly** | `RepaintBoundary` outside the tree needs a pipeline owner and an explicit frame. It fails on some devices; the text fallback is not a nicety but the contract |
| **The Friends tab drifts toward a feed** | Every element must pass §16's test. Written into the definition of done so a later phase has to argue with it deliberately |
| **Phase 5's reuse note was optimistic** | Recorded in §3 rather than glossed. The repository was right; the provider was not, and the refactor is Task 3 |
| **Two haversines** | Caught in self-review before it happened. Task 4 moves the existing private one into `shared/utils` rather than writing a second |

---

## 9. Process record

Three sections, presented and approved individually. The device was queried first — the
finding that shapes the phase is that `friends` is empty and Supabase does authentication
only, which is what turned "add a friend" from a feature into a decision.

`flutter pub add --dry-run share_plus` was run **before** the share options were offered,
not after — the Protomaps lesson from Phase 2, and the geocoding API lesson from Phase 5,
where a package that resolved still did not have the shape the plan assumed.
