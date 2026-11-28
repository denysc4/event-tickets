# Recompute critic verdicts instead of trusting the label

**Context:** `/et-critique`, feature `01-skeleton`, round 1.

**What happened:** `plan-executor` returned `Verdict: concerns` with 5 major findings. Both
critic agents already define `blocking` as ≥1 critical or ≥2 major, so the correct verdict was
`blocking`. The orchestrator noticed the mismatch and re-ran both critics, but nothing in the
skill required that check.

**Why:** the verdict label is the critic's own summary, and a model can mislabel it while listing
the findings correctly. The re-run decision depends on the verdict, so a wrong label can let a
spec with several serious problems skip its second review.

**Change:** step 2 of `.claude/skills/et-critique/SKILL.md` now says to recompute each verdict
from the finding severities, use the recomputed one, and note any mismatch in `critique.md`.
