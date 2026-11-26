---
name: et-code
description: Pipeline stage 4 — implement spec.md task by task until the specs from test-plan.md are green, then run bin/et check.
argument-hint: <NN-slug | slug>
disable-model-invocation: true
---

Stage 4 of the pipeline. Read `docs/pipeline.md` first.

## 0. Gate

Resolve the feature folder. Refuse (⛔) unless `test-plan.md` exists — run `/et-tests` first.
Switch to the feature branch.

## 1. Implement task by task

Follow `spec.md` → Tasks in order. For each task:

1. Write the minimal code that makes its specs pass. Keep to the Approach; follow the
   invariants in `CLAUDE.md`.
2. `bin/et rspec <that task's specs>` → green. Then `bin/et rubocop <changed files>`.
3. Tick the task in `spec.md`. Commit: `feat: NN-<slug> — T<n> <task>` (or `fix:` / `refactor:`).

**Never edit a spec from `test-plan.md` to make it pass.** If a spec is wrong, stop and tell the
user what and why; a changed spec goes back through the skeptic (`/et-tests`). The same holds
for DB constraints and invariant tests.

If the Approach turns out not to work, stop and say so — the spec changes via `/et-spec`, not
silently in code.

## 2. Full check

`bin/et check` (rubocop → brakeman → bundler-audit → full rspec). Fix until green. Coverage
below 90% for the new code → add the missing specs and name them in `test-plan.md`.

Light mode (roadmap step 1): build `bin/et`, `docker-compose.yml`, the skeleton and CI; fill the
Commands section of `CLAUDE.md`; the smoke checks from `test-plan.md` are the green bar.

## 3. Commit and hand off

Set `test-plan.md` Status to `green`. Update the roadmap row to `code`. Commit:
`feat: NN-<slug>` (if anything is left). Handoff: tasks done, `bin/et check` result, coverage.
**Run next** = `/clear`, then `/et-review NN-<slug>`.
