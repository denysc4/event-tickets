# Pipeline

Every non-trivial change goes through five stages. Each stage is a skill in
`.claude/skills/et-*`, writes one artifact into `docs/features/NN-<slug>/`, commits it, and ends
with a handoff block. A stage refuses to start when the previous stage's artifact is missing.

The pipeline is ours and evolves: every change to it is recorded in `docs/lessons/`
(see [Changing the pipeline](#changing-the-pipeline)).

## Stages

| Stage | Command | Does | Writes | Gate |
|---|---|---|---|---|
| 1 | `/et-spec <slug>` | Plan the feature, run the spec checklist | `spec.md` | — |
| 2 | `/et-critique <slug>` | Two critics in parallel, fix the spec, ≤2 re-runs | `critique.md` | **STOP: user approves the spec** |
| 3 | `/et-tests <slug>` | Test plan + specs, prove red, skeptic critiques the tests | `test-plan.md` + `spec/**` | — |
| 4 | `/et-code <slug>` | Make specs green, `bin/et check` | code | — |
| 5 | `/et-review <slug>` | Fresh-context `/code-review`, fix findings, propose lessons | `review.md` | **STOP: user approves the PR** |

Requires (refuse if missing): `et-critique` ← `spec.md`; `et-tests` ← `critique.md` with
`Status: approved`; `et-code` ← `test-plan.md`; `et-review` ← `test-plan.md` with
`Status: green`.

## The feature folder

```
docs/features/NN-<slug>/
  spec.md        Goal, roadmap step, acceptance criteria, approach, tasks, out of scope, open questions
  critique.md    Each critic round: verdicts, findings, how each was resolved; conflicts for the user
  test-plan.md   AC → spec file mapping, red proof, skeptic verdict, status
  review.md      Review findings, fixes, lesson candidates, PR link
```

`NN` is the roadmap step number for roadmap features; ad-hoc features take the next free number.
The `<slug>` argument may be given as `NN-slug` or just `slug` — the stage resolves it against
`docs/features/`.

## Branches and commits

- `/et-spec` creates `feat/NN-<slug>` from `main` (or `chore/…` / `fix/…` when that fits better).
- Each stage commits its own artifact with a Conventional Commit:
  `docs(spec): NN-slug`, `docs(critique): NN-slug`, `test: NN-slug`, `feat: NN-slug`,
  `docs(review): NN-slug`. Fix-ups inside a stage use `fix:` / `refactor:`.
- Each stage updates the feature's status in [roadmap.md](roadmap.md) in the same commit.
- Claude never pushes to `main` and never merges a PR.

## Handoff block

Every stage ends its final message with exactly this block:

```md
## ✅ <stage> — NN-<slug>
**What I did** — <artifact written, key numbers (ACs, findings, specs), commit sha>
**Review before continuing** — <the 1–3 things the user should look at, with paths>
**Run next** — `/clear`, then: `/et-<next> NN-<slug>`
```

On a gate stage the block starts with `## ⏸ <stage> — waiting for your approval` and **Run next**
says what the user's "ok" unlocks. On a refusal the block is `## ⛔ <stage> refused` with the
missing artifact and the command that produces it.

`/clear` between stages is recommended: each stage re-reads its inputs from disk.

## Critique loop (stage 2)

1. Dispatch `plan-skeptic` and `plan-executor` **in parallel**, each with only the spec path —
   neither sees the other's output or the conversation that produced the spec. When an approved
   spec is revised, both also get the revision's diff (from the last approval commit) and
   review what changed; unchanged parts are re-opened only for a critical finding.
2. Each returns `LGTM` / `concerns` / `blocking`. `blocking` = ≥1 critical or ≥2 major findings.
3. Fix the spec for every finding you accept; write down why you reject the others.
4. Any `blocking` → re-run both critics on the fixed spec. At most **2 re-runs**; still blocking
   → stop and ask the user.
5. When the critics contradict each other ("add X" vs "X is scope creep"), do not pick silently:
   list the conflict under `## Conflicts for the user` and decide at the gate.

## Short path (trivial changes)

Docs, config, or < ~10 lines with no logic, touching nothing in `app/`, `db/` or `spec/`:
change → `bin/et check` → commit. No feature folder. Anything else takes the full pipeline.

## Light mode (roadmap step 1 only)

Before the skeleton exists there is nothing to unit-test. Stage 3 writes smoke checks instead:
`bin/et up` starts app + Postgres, `bin/et check` is green on the empty app, CI is green.
Stage 4 builds `bin/et`, `docker-compose.yml` and fills the Commands section of `CLAUDE.md`.

## Changing the pipeline

- Claude may **propose** a change to a stage, a critic or this file; it applies it only after
  the user says ok.
- The change and a lesson file in `docs/lessons/` land in the same commit.
- When to write a lesson: see [lessons/README.md](lessons/README.md).
