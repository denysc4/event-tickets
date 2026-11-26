---
name: et-tests
description: Pipeline stage 3 — write test-plan.md and failing specs for every AC, prove they fail for the right reason, and have plan-skeptic critique the tests.
argument-hint: <NN-slug | slug>
disable-model-invocation: true
---

Stage 3 of the pipeline. Read `docs/pipeline.md` first.

## 0. Gate

Resolve the feature folder. Refuse (⛔) unless `critique.md` has `Status: approved` — run
`/et-critique` first. Switch to the feature branch.

## 1. Plan the tests

Map every AC in `spec.md` to the specs that prove it. Pick the lowest level that proves the
behaviour: model → service → policy → request → job → system (Capybara) for UI flows. Each
invariant the spec touches gets a test that *tries to break it* (oversell, double check-in,
replayed job, forged token). Concurrency → a real-thread spec with an exact expected count.

## 2. Write the specs — no production code

Write only files under `spec/` (plus factories). Do not touch `app/`, `db/`, `config/` in this
stage, except what a spec cannot even load without (then say so in the plan).

## 3. Prove red

Run the new specs: `bin/et rspec <files>`. Every one must fail **because the behaviour is
missing** — a missing route, method or record, a wrong value — not because of a typo, a broken
factory or a load error. Fix the specs until that is true. Record the failure reason per spec.

Light mode (roadmap step 1): the "specs" are the smoke checks from `docs/pipeline.md`; prove they
fail before the skeleton exists (e.g. `bin/et` missing) and record that.

## 4. Write `docs/features/NN-<slug>/test-plan.md`

```md
# Test plan — NN-<slug>

**Status:** red

| AC | Spec | Level | Red reason |
|---|---|---|---|
| AC-1 | spec/services/reserve_tickets_spec.rb:12 | service | NameError → uninitialized constant ReserveTickets (expected: service missing) |

## Invariant tests
- <invariant> — <spec:line> — <how it tries to break it>

## Skeptic review
**Verdict:** <verdict>
| # | Severity | Finding | Resolution |
|---|---|---|---|
```

## 5. Critique the tests

Dispatch `subagent_type: plan-skeptic` with `mode: tests` + the `test-plan.md` path only. Resolve
findings as in stage 2 (accept → change specs, re-prove red; reject → reason). `blocking` →
re-run once more; at most 2 re-runs, then ask the user.

## 6. Commit and hand off

Update the roadmap row to `tests`. Commit specs + `test-plan.md`: `test: NN-<slug>`.
Handoff: number of specs, ACs covered, skeptic verdict. **Run next** = `/clear`, then
`/et-code NN-<slug>`.
