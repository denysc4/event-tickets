# Lessons

What we learned while building this project and its pipeline. A lesson explains **why** a rule
exists; the rule itself lives where it is enforced (`CLAUDE.md`, a skill, an agent, `bin/et`).

## When to write one

Claude writes a lesson, without being asked, when:

- the pipeline changes (skills, agents, `docs/pipeline.md`, `CLAUDE.md`, `bin/et`);
- a stage fails or uses up its 2 re-runs;
- a critic or the review missed something that surfaced later;
- the user corrects Claude.

`/et-review` also proposes lesson candidates at the end of every feature.

## Format

One file per lesson: `YYYY-MM-DD-<slug>.md`

```md
# <title>

**Context:** <stage and feature, or "pipeline setup">
**What happened:** <the problem or the change>
**Why:** <the cause>
**Change:** <what changed in the pipeline / CLAUDE.md / bin/et, with the commit>
```

## Index

Newest first.

- [2026-11-30 — Re-critique a revised spec on its diff](2026-11-30-diff-scoped-re-critique.md)
- [2026-11-30 — A review finding counts only once it reproduces](2026-11-30-reproduce-review-findings.md)
- [2026-11-29 — Verify a tool's output before writing checks against it](2026-11-29-verify-tool-output-assumptions.md)
- [2026-11-29 — `bin/et` is the single entry point](2026-11-29-bin-et-entry-point.md)
- [2026-11-29 — Recompute critic verdicts](2026-11-29-recompute-critic-verdicts.md)
- [2026-11-27 — Own pipeline instead of SDD](2026-11-27-own-pipeline-over-sdd.md)
