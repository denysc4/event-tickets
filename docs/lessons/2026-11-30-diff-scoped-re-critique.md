# Re-critique a revised spec on its diff

**Context:** `/et-critique 01-skeleton`, revisions 2–4.

**What happened:** step 1 went through 4 spec revisions, 7 critique rounds and 4 approval gates.
Revisions 3 and 4 each changed one piece (`bin/et` unsets `COMPOSE_PROJECT_NAME`; `bin/et up`
checks `web`/`css` health itself), but both critics re-read the whole spec, which had grown to
492 lines. Round 6 was mostly about the new post-check, but it also spent effort on parts that
were already approved: AC-3's size was flagged in rounds 3, 4 and 6 and rejected each time
under the same user decision.

**Why:** the critics got only the spec path. That keeps them independent, but it does not tell
them what changed, so every revision round was a full first-round review of an approved
document. The cost grew with the spec, not with the change.

**Change:** on a revision of an approved spec, `/et-critique` writes
`git diff <last "docs(critique): approve" commit>..HEAD -- spec.md` to a scratchpad file and
passes `revision diff: <path>` to both critics. `plan-skeptic` and `plan-executor` review the
changed sections and the ACs, tasks and Approach lines they touch, re-open unchanged parts only
for a critical finding, and mark the verdict `revision round:`. The diff is raw data, not a
summary, so the critics stay independent. `docs/pipeline.md` (critique loop, step 1) says the
same. Commit: `chore(pipeline): lessons from the 01-skeleton review`.
