---
name: et-review
description: Pipeline stage 5 — fresh-context code review of the feature branch, fix findings, propose lessons, then stop for the user's approval before opening the PR.
argument-hint: <NN-slug | slug>
disable-model-invocation: true
---

Stage 5 of the pipeline. Read `docs/pipeline.md` first.

## 0. Gate

Resolve the feature folder. Refuse (⛔) unless `test-plan.md` has `Status: green` — run
`/et-code` first. Switch to the feature branch.

If `review.md` exists with `Status: awaiting approval` and the user approves, skip to step 5.

## 1. Review

Run the `code-review` skill (level `high`) on the branch diff against `main`. It reviews with
fresh context; do not pre-explain the code to it. Then check yourself, against `spec.md`:

- every AC is delivered and its spec is green;
- every invariant the spec touches is kept in the code, not only in the tests;
- nothing outside the spec's scope slipped in.

## 2. Fix

A finding is **confirmed** only when its failure scenario was reproduced, or, when reproducing
it is impractical (needs production, another OS, a later feature), its claim was checked against
the installed gem's or tool's source. A finding that does not reproduce is rejected in
`review.md` with the command that was run and what it showed.

Fix each confirmed finding (commit `fix: NN-<slug> — <finding>`), re-run the related specs, then
`bin/et check`. A finding that needs a design change → stop and ask the user.

## 3. Lesson candidates

Look back over this feature's artifacts (`critique.md`, `test-plan.md`, review findings, the
conversation): what did a critic miss that surfaced later, where did a stage loop, where did
the user correct you, what in the pipeline felt wasteful? Propose 0–3 lessons, each with the
pipeline change it implies. Do not write or apply them until the user says which ones.

## 4. Write `docs/features/NN-<slug>/review.md` and stop

```md
# Review — NN-<slug>

**Status:** awaiting approval

| # | Source | Severity | Finding | Resolution |
|---|---|---|---|---|

## AC check
- AC-1 ✅ <spec>

## Lesson candidates
1. <what happened> → proposed change: <skill / agent / CLAUDE.md / bin/et>

## PR
<title and body draft>
```

Update the roadmap row to `review`. Commit `docs(review): NN-<slug>`. End with the **⏸ gate**
handoff: findings fixed, `bin/et check` result, lesson candidates, the PR draft. **Run next** =
"reply `ok` (+ which lessons to apply)".

## 5. On approval

- Write the approved lessons in `docs/lessons/` (format and index in `docs/lessons/README.md`)
  and apply their pipeline changes in the same commit.
- Push the branch and open the PR with `gh pr create` (body ends with the attribution line from
  the system reminder). No remote yet → say so and stop; the user merges locally.
- Set `review.md` Status to `done` with the PR link; roadmap row to `done` (it means "PR open" —
  merging is the user's).
- Final handoff: PR link. **Run next** = the next `todo` step of `docs/roadmap.md` →
  `/clear`, then `/et-spec NN-<slug>`.
- Never merge.
