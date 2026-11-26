# Own pipeline instead of SDD

**Context:** pipeline setup, before roadmap step 1.

**What happened:** We needed a per-task flow: plan → check → critique → fix → tests → test check
→ code → code check → review. Candidates:

- `planning` plugin (umputun/cc-thingz): `/planning:make` + `plan-review` agent — checks a plan
  against its own template, does not critique.
- [genkovich/sdd](https://github.com/genkovich/sdd) v2.4.1 — covers the whole flow (spec,
  devil's advocate, critic, TDD engine, review, ship), stores artifacts per feature and ends every
  stage with a "Run next" handoff.
- Ready-made critics: [oh-my-claudecode `critic`](https://github.com/Yeachan-Heo/oh-my-claudecode/blob/main/agents/critic.md)
  (MIT), [salesforcedx-vscode `plan-adversary`](https://github.com/forcedotcom/salesforcedx-vscode/blob/main/.claude/agents/plan-adversary.md)
  (BSD-3).

We chose our own pipeline and borrowed from SDD only the feature-folder layout, the stage gating
and the handoff block. Critics are our own, built from techniques of the two critics above.

**Why:** SDD is heavy (up to 13 stages per feature, Arc42 SAD, OpenAPI) and stack-agnostic, so its
critics know nothing about Rails or our invariants. We want a pipeline small enough to change as
we go, and the changes themselves are part of what this project shows.

**Change:** `docs/pipeline.md`, `.claude/skills/et-*`, `.claude/agents/plan-skeptic.md`,
`.claude/agents/plan-executor.md`, `CLAUDE.md`. Two critics on different models (`opus`,
`sonnet`) with different lenses, so their errors correlate less. Revisit: if the critics keep
missing Rails-specific issues, adjust their checklists; if we want cross-vendor diversity, add a
third critic via Codex CLI.
