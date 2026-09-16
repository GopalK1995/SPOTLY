# Spotly Phase 8 — Sync

**Goal:** A discovery survives losing the phone, and the people in the app are real.

Everything Spotly has built so far lives on one device. Phase 6 shipped a Friends tab whose friends
are rows the seeder wrote. Phase 7 shipped a settings screen with two switches that say "Arrives
with sync" because they have nothing to fire on. This is that phase.

## §1 The identity problem, found before designing anything

Local ids are minted as `a-${now.microsecondsSinceEpoch}`. That is unique **on one device**, which
was all it ever had to be. It is not unique across devices, and the value is guessable.

Worse, and more immediately: **seeded animals are `a1` through `a30` on every install.** If any
device ever uploaded one, it would collide with the same id on every other device, and the first
writer would own an animal thirty other people also think they have.

So the rule that "seeded data never leaves the device", which earlier phases wrote down as an
honesty principle, is now load-bearing for correctness. It gets a test that fails loudly rather
than a comment.

**Decisions:**

| | |
|---|---|
| New ids | **UUID v4**, minted locally. Offline capture must produce a final id with no server round trip, so server-generated ids are out |
| Existing local ids | Grandfathered. They are unique within one device's history, and nothing has ever synced, so there is nothing to collide with yet |
| Seeded ids | **Never uploaded.** Enforced by the outbox, not by hope |

## §2 What syncs, and which way

| Entity | Up | Down | Why |
|---|---|---|---|
| `users` (own row) | ✅ | — | So friends can see a name and photo |
| `users` (others) | — | ✅ | Arriving via friendships |
| `animals` | ✅ own | ✅ nearby | The shared map is the product |
| `sightings` | ✅ own | ✅ for visible animals | §32's aggregate health data |
| `friendships` | ✅ own | ✅ incoming | Both halves needed for a request to exist |
| `user_badges` | ✅ own | — | Yours; nobody queries anyone else's |
| `species`, `badges` | — | — | Reference data, reconciled locally every launch since Phase 5. A table that changes twice a year is not worth a sync path |

## §3 The outbox

Local writes do not call the network. They append to a `sync_outbox` table in the same Drift
transaction as the write itself.

That transaction boundary is the whole design. A capture that succeeds locally and then loses
signal must still be queued; a capture that fails locally must not be. Making the enqueue part of
the same transaction is the only way those two facts cannot disagree.

Each row: `id`, `entity`, `entityId`, `op`, `payload` (JSON), `createdAt`, `attempts`,
`lastError`. Drained oldest-first. A row that fails is left in place with `attempts` incremented,
so the queue is a record of what has not happened yet rather than a log of what was tried.

**Nothing with a `seed-` owner or a seeded id is ever enqueued.** Checked at enqueue, because a
check at drain time is a check that runs on a device that may never come back online.

## §4 Conflict

- **Sightings are immutable.** Written once, never updated. Conflict is impossible by shape, which
  is worth more than any resolution strategy.
- **Animals** are last-write-wins on `updated_at`, with one exception: `created_by` and `created_at`
  are set once and never overwritten. Someone else confirming your animal must not be able to take
  ownership of it.
- **Friendships** are keyed `(user_id, friend_user_id)` and idempotent: re-sending one is a no-op.

Every push is an **upsert keyed by the row's own id**, so a retry after an ambiguous failure — the
write landed but the response was lost — cannot create a duplicate.

## §5 Row-level security

Postgres enforces this, not the client. The client is a phone and can be lied to.

| Table | Read | Write |
|---|---|---|
| `animals` | anyone signed in | only rows where `created_by = auth.uid()` |
| `sightings` | anyone signed in | insert only, and only `user_id = auth.uid()` |
| `users` | anyone signed in | only your own row |
| `friendships` | only rows you are one half of | only rows where `user_id = auth.uid()` |
| `user_badges` | only your own | only your own |

Sightings are **insert-only at the database level**: no update policy and no delete policy exist,
so §32's health record cannot be quietly rewritten by the person who wrote it.

## §6 Photos

Supabase Storage, one bucket, path `animals/<animal_id>/<sighting_id>.jpg`.

§26 asks for compression before upload, which Phase 3 deferred because there was nothing to upload
to. An uncompressed 12MP capture is ~4 MB; this is the phase where that becomes someone's mobile
data.

The photo uploads **after** the row. A discovery with a missing photo is a discovery; a photo with
no discovery is an orphan nobody will ever collect.

## §7 What sync must never do

- **Never block the UI.** Capture, confirm and publish complete locally and return. Sync happens
  after, and its failure is never the user's problem to solve mid-action.
- **Never upload an exact position.** Positions are fuzzed ~150m at capture (§22). The fuzzed value
  is the only one stored, so this is already true — and gets a test that would fail if it stopped
  being true.
- **Never upload seeded people or their animals.**
- **Never delete local data because the server disagrees.** A pull that returns nothing is a
  network fault far more often than it is a deletion.

## §8 Definition of done

1. Schema and RLS applied; `get_advisors` reports no security findings.
2. New ids are UUID v4.
3. Every local write enqueues in the same transaction, and nothing seeded ever enqueues.
4. Push drains oldest-first, retries safely, and upserts idempotently.
5. Pull merges without deleting local rows.
6. Sync never blocks a user action.
7. Airplane mode: capture works, queues, and drains on reconnect.
8. Two devices, one account: a discovery made on one appears on the other.
9. No coordinate finer than the fuzzed position ever leaves the device.
10. `flutter analyze` clean, every test green, mutation-checked, device-verified.
