---
name: et-critique
description: Pipeline stage 2 — two independent critics (plan-skeptic, plan-executor) critique spec.md, fix it in up to 2 re-runs, then stop for the user's approval.
argument-hint: <NN-slug | slug>
disable-model-invocation: true
---

Stage 2 of the pipeline. Read `docs/pipeline.md` first (critique loop, handoff, commits).

## 0. Gate

Resolve the feature folder. Refuse (⛔ handoff, run `/et-spec`) when `spec.md` is missing.
Switch to the feature branch.

If `critique.md` exists with `Status: awaiting approval` and the user's message approves the
spec, skip to step 4. If the user asked for changes instead, apply them to `spec.md` and run a
new round from step 1.

## 1. Dispatch both critics in parallel

In one message, two Agent calls:

- `subagent_type: plan-skeptic`, prompt: `mode: spec` + the spec path. Nothing else.
- `subagent_type: plan-executor`, prompt: the spec path. Nothing else.

Do not summarize the spec, the conversation or your intentions for them — independence is the
point. Wait for both.

**Revision of an approved spec** (an earlier `docs(critique): approve NN-<slug>` commit exists):
write `git diff <that commit>..HEAD -- docs/features/NN-<slug>/spec.md` to a file in the
scratchpad and add `revision diff: <path>` to both prompts. The critics review the changed
sections and what they touch; unchanged parts are re-opened only for a critical finding. The
diff is data, not a summary, so independence holds. Re-runs of a revision round keep the same
diff base.

## 2. Resolve the findings

For each finding: **accept** → change `spec.md`; **reject** → one-line reason. Never reject a
critical finding about double sale, double check-in, money or security without asking the user.
A forced hard-to-reverse decision → write an ADR (`docs/adr/README.md`).

Recompute each critic's verdict from its finding severities (`blocking` = ≥1 critical or ≥2
major). If the label disagrees, use the recomputed verdict and note the mismatch in
`critique.md`.

Critics that contradict each other → do not pick; put it under Conflicts for the user.

Any `blocking` verdict → re-run **both** critics on the fixed spec (step 1). At most **2
re-runs**. Still blocking after the 2nd re-run → stop, write a lesson candidate in
`critique.md`, and ask the user how to proceed.

## 3. Write `docs/features/NN-<slug>/critique.md` and stop

```md
# Critique — NN-<slug>

**Status:** awaiting approval

## Round 1
**plan-skeptic:** <verdict> · **plan-executor:** <verdict>

| # | Critic | Severity | Finding | Resolution |
|---|---|---|---|---|
| 1 | skeptic | major | <claim> | accepted — <what changed in spec.md> |
| 2 | executor | minor | <claim> | rejected — <why> |

## Round 2
…

## Conflicts for the user
- <skeptic says … / executor says … — my recommendation: …>

## Open questions for the user
- <from the critics' Open questions, only what the user must decide>
```

Set `spec.md` Status to `critiqued`. Update the roadmap row to `critique`. Commit:
`docs(critique): NN-<slug>`.

End with the **⏸ gate** handoff: summarize verdicts per round, the count of accepted/rejected
findings, every conflict and open question. **Run next** = "reply `ok` (or your changes) here,
then `/et-tests NN-<slug>`".

## 4. On approval

Set `critique.md` Status to `approved` and `spec.md` Status to `approved`, record the user's
decisions on conflicts/open questions in both files, commit `docs(critique): approve NN-<slug>`,
and hand off with **Run next** = `/clear`, then `/et-tests NN-<slug>`.
