# Execution Ledger — Spotly Phase 0 + Map

Plan: `docs/superpowers/plans/2026-08-23-spotly-phase0-map.md`
Mode: subagent-driven-development (fresh implementer per task + reviewer after each)

| Task | Status | Notes |
|---|---|---|
| 1 Scaffold, theme, CI | APPROVED | 995de6f + test fix · analyze clean · 4 tests green |
| 2 Domain models | APPROVED | 2b6f658 · contract verified by controller · 7 green |
| 3 Interfaces + guard | APPROVED | 8bd3286 · guard probe caught planted violation · 10 green |
| 4 Drift schema | APPROVED | be4861c · @DataClassName('AnimalRow') · 11 green |
| 5 Seed + Drift repo | APPROVED | 6b77c89 · radius filter proven (30 -> 0) · 14 green |
| 6 LocationService | APPROVED | 5befd7d · found vacuous test in brief, fixed · 17 green |
| 7 Tile provider | APPROVED | 51f427a · ran parallel with 6, no collision · 17 green |
| 8 App shell | relaunched after session limit | wrote nothing before dying; tree was clean |
| 9 Map + markers | pending | |

## Rulings

_(Ruling: what was decided — why — what it costs if wrong)_

**Ruling (Task 1): bumped flutter_riverpod to ^3.4.2 and riverpod_annotation to ^4.0.6.**
Why — the plan's literal `pub add` resolved riverpod_annotation ^2.6.1 and drift ^2.34.3, whose
generators need mutually exclusive versions of `build` (riverpod_generator wants ^2.0.0,
drift_dev wants ^3.0.0+). Version solving failed outright; there was no combination at the
plan's implied majors. Cost if wrong — any Riverpod 2.x-specific syntax pasted from the plan into
a later task will not compile against 4.0.8, and that task must adapt the syntax. The public
code-gen API (`@riverpod`, Notifier) is stable across the bump, so the expected cost is low.

**Ruling (Task 1): integration_test added as an SDK package, not a hosted one.**
Why — `flutter pub add --dev integration_test` errors; it must be
`flutter pub add "dev:integration_test:{sdk: flutter}"`. Plan text was wrong. Cost if wrong — none,
this is the only syntax that works.

**Note (Task 1): mockito appears in pubspec.lock** as a transitive dependency of drift_dev. It is
not used and the no-mocking-framework rule still binds all test code. Flagged so a later reviewer
does not read its presence as permission.

**Ruling (Task 1 review): strengthened theme_test rather than deferring it, despite the reviewer
marking it non-blocking.** Why — mutation testing proved the suite passed with a wrong `rare`
colour: only 3 of 6 palette values and 1 of 5 rarity values were asserted, the rest covered by a
set-size check that any distinct-but-wrong value satisfies. The design system is load-bearing for
all 9 tasks, and the fix was five lines. Verified by re-running the reviewer's exact mutation:
now fails as it should. Cost if wrong — negligible; the change only adds assertions.

**Process deviation:** this fix was made by the controller directly rather than by resuming the
implementer, because the change is five lines of test assertions. The skill's fix-round protocol
(resume implementer for rounds 1-3) is intended for substantive rework.

**Ruling (Task 2): skipped a full agent review, controller verified the contract directly.**
Why — 65 lines of verbatim pure-Dart data classes, already mutation-checked by the implementer,
analyze clean. A fresh reviewer's unique value (quality judgement) is low for data classes; the
only real risk was signature drift, since Tasks 3/5/9 reference these by exact name. Verified every
field name, type and import directly. Cost if wrong — a subtle quality issue in a data class goes
unnoticed; bounded, because Tasks 3 and 5 fail loudly if a signature is wrong.

**Finding (Task 3): the architecture guard is proven, not decorative.** A planted
`import 'package:drift/drift.dart'` in `lib/features/_probe/probe.dart` made the test fail and
named the file. Probe removed; 10/10 green.

**Ruling (Task 3): dropped `package:collection` from the fake.** Why — `collection` is only a
transitive dep (via flutter_test), so importing it directly tripped `depend_on_referenced_packages`
and broke a clean analyze. The brief's own fallback said prefer rewriting over adding a dependency;
`.firstOrNull` replaced with a 4-line loop. Cost if wrong — none, behaviour identical.

**Finding (Task 4): the predicted Animal name collision was eliminated at the source, not worked
around.** The plan prescribed a prefixed import in Task 5 — a downstream workaround repeated at
every call site. Task 4 instead applied `@DataClassName('AnimalRow')` to the Animals table, so
Drift never generates a colliding class. The domain model `Animal` is untouched. Task 5 therefore
has no collision to handle. This is a better fix than the plan's, and it only surfaced because the
plan's self-review forced the hazard to be written down where a brief could act on it early.

**Finding (Tasks 5 and 6): two more vacuous tests in the plan, both caught by the standing
mutation-check requirement.**
- Task 5: `nearby()` was tested with a 50km radius covering all 30 seeded animals, so it would
  have passed with the filter stubbed out entirely. Extra assertion added at 100m from a distant
  point: real filter returns 0, no-op filter returns 30.
- Task 6: the "denied" test constructed `FakeLocationService(granted: false)` with `position`
  defaulting to null, so mutating `current()` to ignore `granted` STILL returned null and the test
  passed for the wrong reason. Fixed by passing a non-null position under `granted: false`.

Three vacuous tests found in total (Task 1's colours, Task 5's radius, Task 6's permission gate).
All three were in MY plan's test code, and none would have been caught by running the suite —
only by deliberately breaking the implementation. The mutation-check requirement was added to the
briefs after Task 1's review; it has since paid for itself twice.

**Ruling: Tasks 6 and 7 ran in parallel.** Why — genuinely disjoint file sets (`lib/core/location/`
vs `lib/core/maps/`), no shared dependencies, neither reads the other's output. The plan ordered
them sequentially by habit, not necessity. Both agents were given explicit path boundaries and told
to stage only their own files rather than `git add -A`. Outcome: no collision, both clean.
Cost if wrong — a merge conflict or a cross-staged commit; neither occurred.
