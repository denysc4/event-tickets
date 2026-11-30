# Review — 01-skeleton

**Status:** done (approved 2026-11-30 with lessons 1–3 and finding 7; PR: https://github.com/denysc4/event-tickets/pull/1)

`/code-review high` on `main...feat/01-skeleton` (fresh context), then a check against
`spec.md`. 9 findings: 3 fixed (one of them, #7, after approval), 2 moved to the backlog, 4 rejected.
`bin/et check` after the fixes: exit 0.

| # | Source | Severity | Finding | Resolution |
|---|---|---|---|---|
| 1 | code-review | important | `css` healthcheck (`test -s app/assets/builds/tailwind.css`) passes on a file left on the bind mount by an earlier `up`, so a broken Tailwind build would still count as healthy | rejected: not reproduced. The scenario assumed the `[always]` watcher keeps running after a failed first build. On tailwindcss v4.3.4 it exits. A bad `@import` and an unknown `@apply` class each made `bin/et up` exit 1 with `container event-tickets-css-1 exited (0)`, even though the old `tailwind.css` was still there |
| 2 | code-review | nit | Dev Action Cable allows only `localhost` origins, but `up` prints `127.0.0.1` | backlog ("Dev URLs"). Nothing uses Action Cable until step 4, and the spec chose `127.0.0.1` on purpose (critique round 3 #3) |
| 3 | code-review | nit | `action_mailer.default_url_options` hardcodes `port: 3000`, while `up` may pick another port | backlog ("Dev URLs"). There are no mailers until step 5 |
| 4 | code-review | nit | web-console never renders: requests come through Docker's gateway (`172.25.0.1`) | fixed in `851a079`. `config.web_console.allowed_ips` now covers Docker's pools, which is safe because `web` is published on `127.0.0.1` only. Checked: before the fix, the log had `Cannot render console from 172.25.0.1!`. After it, a dev 404 page has `id="console"` and the log has no such line |
| 5 | code-review | nit | `brakeman --ensure-latest` turns every PR red when a new Brakeman ships | rejected: accepted at the first gate as security-gate non-determinism (critique round 1 #4) |
| 6 | code-review | nit | Containers run as root, so files on the bind mount are root-owned on a Linux host | rejected: an accepted risk already recorded in the Approach ("File ownership", critique round 4 #6). The dev host is macOS |
| 7 | code-review | nit | `bin/et help` and `CLAUDE.md` say `RAILS_ENV`/`CI` are forwarded, but `up`'s services ignore them | fixed in `736a3ad` after approval: `bin/et help` and `CLAUDE.md` now say "to one-off commands (not to `up`'s services)", with a paragraph in the `bin/et` lesson. `skeleton.sh AC-2 AC-8`: 68 checks, 0 failed |
| 8 | code-review | nit | `CI=false` turns the coverage gate on (`ENV["CI"]` is truthy for any non-empty value) | rejected: the docs promise "no coverage gate unless `CI` is set", and `CI=false` is set. `test.rb` keeps Rails' generated `ENV["CI"].present?`, and the two agree |
| 9 | code-review | nit | Fresh state in `skeleton.sh` runs `git clone --branch HEAD` on a detached checkout, after `down -v` and `docker rmi` already ran | fixed in `777ba40`. The clone now runs first and checks out HEAD's commit. Checked: cloning from a detached `HEAD~2` worktree checks out `9f391b5`, and `bash -n` passes. The destructive AC-1/AC-3 run was not repeated, since its checks are unchanged |
| — | self | — | Out-of-scope change: `.claude/skills/et-critique/SKILL.md` (`794f696`) | kept: a pipeline change committed with its lesson (`2026-11-29-recompute-critic-verdicts.md`), so it follows the rules. Named in the PR body |

## AC check

Evidence: test plan revision 4 (`Status: green`). T9 fresh-state run of `skeleton.sh AC-1 AC-3`:
121 checks, 0 failed. Default run: 129 checks, 0 failed. PR #1 CI `check`: success on `b427682`.

- AC-1 ✅ `spec/smoke/skeleton.sh AC-1` (fresh state: image built, PG 17, test DB, idempotent)
- AC-2 ✅ `skeleton.sh AC-2` (usage and exit codes, `docker` stub, `Docker is not running`)
- AC-3 ✅ `skeleton.sh AC-3` (port cases, unhealthy case, four post-check cases, project name case)
- AC-4 ✅ `skeleton.sh AC-4` plus `spec/requests/health_spec.rb` and `spec/smoke/environment_spec.rb`. `bin/et check` exits 0 after the review fixes
- AC-5 ✅ `skeleton.sh AC-5` (rubocop stops the chain, failing example, coverage gate; focused run not gated)
- AC-6 ✅ `skeleton.sh AC-6` plus T6a (Codecov lists `app/` files) and T6c (red proof on `chore/ci-red-proof`)
- AC-7 ✅ `skeleton.sh AC-7` (README content, both badge URLs serve SVG)
- AC-8 ✅ `skeleton.sh AC-8` (`CLAUDE.md` Commands match `bin/et help`, `project.md`, ADR 0001 `accepted`)

Invariants: this step touches none of them (no seats, money, QR tokens or jobs).

## Lesson candidates

All three approved and applied in `9345c9f` (`chore(pipeline)`): lesson 1 updates
`2026-11-29-verify-tool-output-assumptions.md`, lessons 2 and 3 are
`2026-11-30-reproduce-review-findings.md` and `2026-11-30-diff-scoped-re-critique.md`.

1. **Tool assumptions reopened the spec twice.** Three times, the spec trusted a third-party
   tool's output or exit code from memory: SimpleCov paths, compose writing to stderr, and
   compose's exit code after `--wait-timeout`. Two of those sent an approved spec back through
   the full critique → tests loop (revisions 2 and 4). Neither critic could catch them, because
   both read only the spec. The existing lesson `2026-11-29-verify-tool-output-assumptions.md`
   already names the fix as a candidate for this review. → **Proposed change:** add a line to the
   `/et-spec` checklist: *"Every claim about a third-party tool's output, exit code or default
   that an AC or a config relies on is either checked against the installed version (command
   and result in the Approach), or a task says 'verify in T<n>' before tests are written
   against it."* Update that lesson's **Change** line.
2. **The review's only `important` finding was a false positive.** The reviewer reasoned that
   the `[always]` watcher survives a failed first build. Running it took two minutes and showed
   the watcher exits instead. `/et-review` says "fix each confirmed finding" but does not define
   "confirmed". → **Proposed change:** in `/et-review` step 2, a finding counts as confirmed only
   once its failure scenario is reproduced, or its claim is checked against the installed
   gem's or tool's source when reproducing it is impractical. A finding that does not reproduce
   is recorded as rejected, with the command that was run.
3. **Revisions after approval re-ran the full critique.** This skeleton went through 4 spec
   revisions, 7 critique rounds and 4 approval gates. Revisions 3 and 4 each changed one piece
   (`COMPOSE_PROJECT_NAME`, then the `up` health post-check), but both critics re-read the
   whole spec, now 492 lines. Round 6 was mostly about the new post-check, plus a round-trip
   on AC-3's size, which was flagged in rounds 3, 4 and 6 and rejected each time. → **Proposed
   change:** when `/et-critique` runs on a revision of an approved spec, it gives the critics
   the spec path *and* the revision's commit range. They review the changed sections and the
   ACs those sections touch, and an unchanged part is re-opened only for a critical finding.

## PR

https://github.com/denysc4/event-tickets/pull/1 — the draft PR's body was replaced with the one
below and the PR was marked ready. Claude does not merge.

**Title:** `feat: 01-skeleton — Rails 8.1 on Ruby 4.0, bin/et, CI in Docker`

**Body:**

> Roadmap step 1 (light mode). Spec, critique, test plan and review are in
> `docs/features/01-skeleton/`.
>
> - Rails 8.1 / Ruby 4.0 / Postgres 17, with dev containers from `docker-compose.yml` and `Dockerfile.dev`
> - `bin/et` is the only entry point (ADR 0001). `bin/et up` picks the first free port in 3000–3009 (`ET_PORT` overrides it) and checks that `web` and `css` are healthy before it prints the URL, because Compose v5.0.2's `--wait` can exit 0 on a timeout
> - RSpec + SimpleCov (90% gate in CI). `bin/et check` runs rubocop → brakeman → bundler-audit → rspec and stops at the first failure
> - CI is one job: it builds the dev image with a GHA layer cache, runs `bin/et setup` and `bin/et check`, and uploads coverage to Codecov via OIDC
> - README with CI and Codecov badges, `docs/project.md`, ADR 0001 accepted
> - Pipeline: `/et-critique` now recomputes critic verdicts (`794f696`, with its lesson)
>
> **Verification:** `spec/smoke/skeleton.sh`, a host-side bash smoke suite, ran AC-1 and AC-3 from a fresh state (121 checks, 0 failed) and AC-2 and AC-4–AC-8 (129 checks, 0 failed). `bin/et check` passes, and the red proof ran on `chore/ci-red-proof`.
>
> **Review:** 9 findings from `/code-review`. Three were fixed: web-console behind Docker's port forward, the fresh-state clone on a detached HEAD, and the `RAILS_ENV`/`CI` forwarding wording. Two went to the backlog (Action Cable origin and mailer port, for steps 4–5), and the rest are rejected with reasons in `review.md`.
>
> **Pipeline:** three lessons from this review (`9345c9f`): `/et-spec` checks third-party tool claims, `/et-review` confirms findings by reproducing them, and `/et-critique` reviews a revised spec on its diff.
>
> 🤖 Generated with [Claude Code](https://claude.com/claude-code)
