---
name: et-spec
description: Pipeline stage 1 — plan a feature into docs/features/NN-<slug>/spec.md and run the spec checklist.
argument-hint: <NN-slug | slug>
disable-model-invocation: true
---

Stage 1 of the pipeline. Read `docs/pipeline.md` first — it defines the feature folder, branches,
commits, handoff block and light mode. This file adds only what is specific to this stage.

## 0. Resolve the feature

- `$ARGUMENTS` is `NN-slug` or `slug`. Match it against `docs/roadmap.md` and `docs/features/`.
  A roadmap step → use its number. Otherwise take the next free `NN`.
- If `spec.md` already exists, this is a revision: read it and change it, do not start over.
- Create the branch `feat/NN-<slug>` from `main` (or switch to it if it exists). Refuse if the
  working tree has unrelated uncommitted changes.

## 1. Gather

Read `CLAUDE.md`, `docs/project.md`, this feature's row in `docs/roadmap.md`, related ADRs, and
the code the feature touches. Facts about the repo are yours to find; **decisions are the
user's** — when the plan forks on something only the user can decide (scope, UX, a trade-off),
ask in one numbered round with your recommended answer for each, then wait.

## 2. Write `docs/features/NN-<slug>/spec.md`

```md
# NN. <Feature title>

**Goal:** <one sentence: who gets what>
**Roadmap step:** [NN — <step>](../../roadmap.md)
**Status:** draft

## Acceptance criteria
- **AC-1** <observable behaviour, testable: given / when / then>
- **AC-2** <the error / authorization / edge case of AC-1>

## Approach
<key decisions, 3–10 bullets: models, columns, services, transactions, jobs, policies, routes.
For each invariant from CLAUDE.md this feature touches, say how it is kept.
A hard-to-reverse decision → write docs/adr/NNNN-<slug>.md (template in docs/adr/README.md) and link it.>

## Tasks
- [ ] T1 <one logical unit> — AC-1
- [ ] T2 … — AC-1, AC-2

## Out of scope
- <what a reader might expect here but belongs elsewhere — name where>

## Open questions
- <only things not decided yet; empty when there are none>
```

Light mode (roadmap step 1): ACs are smoke checks — see `docs/pipeline.md`.

## 3. Checklist (the "check" step)

Go through it and fix the spec until every line holds; report the result in the handoff.

- [ ] Every AC is observable and testable; each happy-path AC has its error/authorization AC.
- [ ] Every AC has ≥1 task; every task cites ≥1 AC (no orphan tasks = no scope creep).
- [ ] Scope matches this feature's roadmap row; later-step work is under Out of scope.
- [ ] Each invariant in CLAUDE.md is either untouched or the Approach says how it is kept.
- [ ] Every new action has a Pundit policy rule; every new table has its constraints/indexes.
- [ ] Names in the spec (files, classes, columns, gems) exist or are marked as new.
- [ ] Every claim about a third-party tool's output, exit code or default that an AC or a config
  relies on is either checked against the installed version (command and result in the
  Approach), or a task says "verify in T<n>" before tests are written against it.
- [ ] Open questions contain nothing the critics would need answered to judge the spec.

## 4. Commit and hand off

- Update the feature row in `docs/roadmap.md` to `spec`.
- Commit `spec.md` (+ any ADR, roadmap): `docs(spec): NN-<slug>`.
- End with the handoff block from `docs/pipeline.md`; **Run next** = `/et-critique NN-<slug>`.
  In **Review before continuing**, point at the ACs and any ADR.
