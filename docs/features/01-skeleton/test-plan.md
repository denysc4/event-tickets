# Test plan — 01-skeleton

**Status:** red
**Mode:** light — smoke checks from the host shell instead of feature specs
([pipeline.md](../../pipeline.md#light-mode-roadmap-step-1-only))

## How to run

`spec/smoke/skeleton.sh [all | AC-1 … AC-8]` — a plain bash 3.2 script (macOS `/bin/bash`, no
host Ruby). It prints one `ok` / `FAIL` line per check, keeps logs on failure and exits 1 if any
check fails.

- No arguments = AC-2, AC-4, AC-5, AC-6, AC-7, AC-8 (non-destructive).
- AC-1 and AC-3 run only when named or with `all`: they reset to the spec's **fresh state**
  first (`docker compose down -v --rmi all`, then `git clone` of HEAD into a temp dir) and run
  in that clone. A guard refuses to run `down` unless `docker-compose.yml` has
  `name: event-tickets`, because `docker compose` otherwise searches parent directories.
- AC-5 edits two files in the working copy for a moment and restores them from a backup on exit
  (also on Ctrl-C).
- AC-6 and AC-7 call `gh` / the network, so they go green only after T6.

The three RSpec smoke examples (AC-4) are ordinary specs, run by `bin/et check`.

**Contract the script relies on** (from the spec, made concrete for stage 4):
- `bin/et help` lists one subcommand per line as `  <name> [args]  <description>` — two-space
  indent, then the name, then at least one more word. Other usage lines must not start with two
  spaces and a lowercase word.
- `bin/et check` prints the step headers `==> rubocop`, `==> brakeman`, `==> bundler-audit`,
  `==> rspec`.
- `docker-compose.yml` has a top-level `name: event-tickets`, and the `css` command line
  contains `tailwindcss:watch` (AC-3 swaps it for `sleep infinity`).
- `CLAUDE.md`'s Commands section names subcommands as `bin/et <name>`. Every such mention
  must be a real subcommand, and every subcommand must be mentioned.

## AC → checks

| AC | Spec | Level | Red reason |
|---|---|---|---|
| AC-1 | spec/smoke/skeleton.sh:176 (`ac1`) | smoke, fresh clone | `FAIL docker-compose.yml exists with 'name: event-tickets'`: the fresh-state guard stops, there is no compose file yet (expected: T2 missing) |
| AC-2 | spec/smoke/skeleton.sh:200 (`ac2`) | smoke | `FAIL bin/et exists and is executable` (expected: T3 missing) |
| AC-3 | spec/smoke/skeleton.sh:242 (`ac3`) | smoke, fresh clone | same guard as AC-1: no `docker-compose.yml` (expected: T2 missing) |
| AC-4 | spec/smoke/skeleton.sh:302 (`ac4`) | smoke | `FAIL bin/et exists and is executable` (expected: T3/T5 missing) |
| AC-4 | spec/requests/health_spec.rb:4 | request | not runnable: no `bin/et`, no app, no `rails_helper` (expected: T1/T4 missing; light mode) |
| AC-4 | spec/smoke/environment_spec.rb:4, :10 | smoke (RSpec) | not runnable, same reason (expected: T1/T4 missing) |
| AC-5 | spec/smoke/skeleton.sh:328 (`ac5`) | smoke | `FAIL bin/et exists and is executable` (expected: T3/T5 missing) |
| AC-6 | spec/smoke/skeleton.sh:395 (`ac6`) | smoke + `gh` | `FAIL .github/workflows/ci.yml exists` (expected: T6 missing) |
| AC-7 | spec/smoke/skeleton.sh:439 (`ac7`) | smoke + network | `FAIL README.md exists` (expected: T7 missing) |
| AC-8 | spec/smoke/skeleton.sh:462 (`ac8`) | smoke | `FAIL bin/et exists and is executable` (expected: T3 missing) |

Red run on 2026-11-29: `spec/smoke/skeleton.sh all` → `8 checks, 8 failed`, exit 1, each for
the reason in the table. No Docker resource was touched: the AC-1/AC-3 guard stopped first.

### What each AC checks

- **AC-1** — before `setup`, the `event-tickets-dev` image is missing (`down --rmi all` worked).
  `setup` exits 0, after which the image exists, so it was built in this run. A runner prints
  `Rails.env`, `current_database` and `SHOW server_version`. Plain, it must print
  `development event_tickets_development 17.x`. With `RAILS_ENV=test` it must exit 0 and print
  `test event_tickets_test 17.x`. That proves the test DB exists **and** that `bin/et` forwards
  `RAILS_ENV`: without forwarding, the test call would answer from the dev DB. A second `setup`
  exits 0.
- **AC-2** — `help` → exit 0, nothing on stderr, and stdout lists **exactly** the 14 approved
  subcommands, each with a description. No arguments and `frobnicate` → exit 1, usage on stderr,
  nothing on stdout. These three run with a stub `docker` first on `PATH` that leaves a marker
  file when called: the marker must not appear. A stub self-test (`bin/et rspec` must call the
  stub) proves that check can fail. Each of the 13 other subcommands, run with
  `DOCKER_HOST=unix:///nonexistent`, must exit 1 with only the line `Docker is not running`.
- **AC-3** — before `up`, nothing answers on port 3000 and `tailwind.css` is absent (fresh
  clone, so only the watcher can create it). `up` exits 0, and at that moment `web` and `css`
  are already healthy (no retry loop) and `GET /up` returns 200. At that point `docker ps` shows
  `web` publishing only `127.0.0.1:3000->3000/tcp` (nothing on `0.0.0.0`/`[::]`) and `db`
  publishing no port. After `tailwind.css` is
  non-empty, `down` leaves no `event-tickets` container and `curl` fails. Port case:
  `nc -l 127.0.0.1 3000` holds the port → `up` exits non-zero, and its log has `address already
  in use` / `port is already allocated`. Unhealthy case: the script
  deletes the CSS built earlier (otherwise `test -s` would pass on the stale file) and swaps the
  `css` command for `sleep infinity` → `up` exits non-zero after 20–150 s.
- **AC-4** — `bin/ci` and `config/ci.rb` are gone. `check` exits 0, the four headers appear in
  order, RSpec reports ≥ 3 examples, 0 failures and nothing pending, and `coverage/coverage.json`
  is rewritten (deleted first) and contains `"/rails/app/` paths, which `codecov.yml` must map.
  (Those paths are there because the `rails` profile tracks `app/`, so they do not prove eager
  loading.) Eager loading is checked directly:
  `CI=true RAILS_ENV=test rails runner` → `eager_load=true`.
- **AC-5** — (1) the `'single quotes'` method → non-zero exit, the output names
  `Style/StringLiterals`, `==> rubocop` appears, and none of the later headers do. (2)
  `expect(1).to eq(2)` → non-zero exit with `1 failure` after `==> rspec`. (3) the uncovered
  15-statement method → non-zero exit, `0 failures` after `==> rspec` (it failed on coverage,
  not on lint or a test), and `below the expected minimum coverage (90.00%)`, which pins the
  threshold value. With the same low coverage, a focused `bin/et rspec health_spec.rb` exits 0
  with `CI` unset and non-zero with `CI=true`, plus the message. That shows the gate is keyed on
  `CI` in both directions. A clean-tree focused run cannot show this: eager loading covers the
  skeleton's `app/` at ~100% either way. A focused
  `bin/et rspec spec/requests/health_spec.rb` with `CI` unset gives exit 0,
  `1 example, 0 failures`, and no coverage message.
- **AC-6** — static: `name: CI`. The triggers are parsed as YAML in the container
  (`bin/et rails runner`), not grepped, and must be `pull_request` plus push to `main` only.
  Then: cancelling only
  for `pull_request`, steps in order (bake → `bin/et setup` → `bin/et check` → Codecov), the
  `type=gha` cache, `coverage/coverage.json` uploaded, no `ruby/setup-ruby` left in any workflow,
  and `codecov.yml` has `/rails/::`. Remote: on `gh pr checks feat/01-skeleton`, every check of the `CI` workflow is `pass`
  (Codecov statuses are ignored, so they cannot turn AC-6 red). A `CI` run
  on `chore/ci-red-proof` concluded `failure`, and its failed log contains `1 failure` (red
  because of the injected example, not infrastructure). That PR is closed and its branch deleted.
  **Manual:** the Codecov page for the PR head SHA lists `app/` files. The script prints the URL.
- **AC-7** — the first heading names the project; the README is not the `rails new` text. Both
  badges use the exact URLs from the spec, each wrapped in a link, and each URL returns 200 with
  an `<svg` body. The Quickstart has `Docker`, `bin/et setup`, `bin/et up` and
  `http://localhost:3000`, and there are links to `docs/`. **Manual:** read the pitch paragraph.
- **AC-8** — the `bin/et …` names in `CLAUDE.md`'s Commands section equal `bin/et help`'s names.
  The section mentions `Gemfile` + `bin/et setup` and no longer says "Not available yet".
  `project.md` has Ruby 4.0 and no Ruby 3.4. Its CI bullet has `bin/et check`, Docker and
  Codecov, and no "service container". Its Local run bullet has `bin/et setup` and `bin/et up`,
  with no `docker compose up` and no `bin/setup`. ADR 0001 is `**Status:** accepted`.

### Harness self-check (not committed)

Besides the red run, the checks were run against fakes in a scratch copy, to show they can both
pass and fail:
- a `bin/et` built to the spec (usage before the Docker check, `Docker is not running`) and
  conforming docs → AC-2 + AC-8: `64 checks, 0 failed`;
- a broken `bin/et` (Docker check before usage, `help` on stderr, `logs` missing, extra compose
  noise) → AC-2 fails on usage, help-on-stdout, the never-touch-Docker marker and
  "no other output";
- the current, stale `CLAUDE.md` / `project.md` / ADR → AC-8 fails 13 checks (every doc check
  except "no service container", which the current text happens to satisfy);
- the AC-5 injections (`inject_after`) produce valid Ruby in the shape of the generated
  `application_helper.rb` and `health_spec.rb`.

## Invariant tests

- _none_. The spec leaves every invariant untouched: no seats, check-ins, money, QR tokens or
  jobs in this step. There is no concurrency claim, so there is no thread spec. Steps 4–6
  depend on Postgres 17 (constraints, row locks), and that is pinned by
  `spec/smoke/environment_spec.rb:4`.

## Notes for stage 4

- AC-6's trigger check needs Docker (`bin/et rails runner`), which is fine: AC-6 runs after
  T6, when the skeleton exists.
- **AC-3 "~120 s".** `up --wait` may return as soon as Docker marks `css` unhealthy
  (`start_period` 20 s + 15 retries × 2 s ≈ 50 s), before the 120 s `--wait-timeout`. The check
  accepts 20–150 s: it must wait for health, bounded by the timeout. That is the AC's intent;
  the spec's "~120 s" is the upper bound.
- `bin/et` runs on the macOS host, so it has to work on bash 3.2 (no `mapfile`, no associative
  arrays, no `${x,,}`). AC-2 runs it with `/usr/bin/env bash` from the host and catches this.

## Skeptic review
**Verdict:** concerns (1 major, 6 minor; recomputed: < 2 major and no critical, so not
`blocking` → no re-run)

| # | Severity | Finding | Resolution |
|---|---|---|---|
| 1 | major | AC-1's `RAILS_ENV=test` runner passes even when `bin/et` does not forward `RAILS_ENV` (it answers from the dev DB) | accepted — the runner prints `Rails.env` + `current_database` + version; dev must be `development event_tickets_development 17.x`, test must be `test event_tickets_test 17.x` |
| 2 | minor | `pull_request` grep also matches the concurrency expression; the push-to-`main` grep matches `pull_request: branches: [main]` | accepted — triggers parsed with `YAML.load_file` in the container (`on` / `true` key); asserts `pull_request=true push=main` |
| 3 | minor | The threshold value is never checked (`minimum_coverage 50` would pass) | accepted — grep `below the expected minimum coverage (90.00%)` |
| 4 | minor | The focused run proves only "CI unset → no gate" | accepted, changed — the suggested clean-tree `CI=true` focused run cannot fail: eager load covers the skeleton's `app/` at ~100%. Instead, with case 3's uncovered method in place, focused CI-unset → exit 0 and focused `CI=true` → non-zero + message |
| 5 | minor | The port-taken case does not check why `up` failed | accepted — log must say `address already in use` / `port is already allocated` |
| 6 | minor | `"/rails/app/` in coverage.json does not prove eager loading (`rails` profile tracks `app/`) | accepted — sentence fixed; new direct check `CI=true RAILS_ENV=test rails runner` → `eager_load=true` |
| 7 | minor | Nothing checks that web is loopback-only and db is unpublished | accepted — AC-3 checks `docker ps` ports after `up`: web only `127.0.0.1:3000->3000/tcp`, db with no `->` |
| q1 | open q | `gh pr checks` includes Codecov statuses, which could turn AC-6 red | accepted — only the checks whose workflow is `CI` count, and all must be `pass` |
| q2 | open q | Does `maintain_test_schema!` create a missing test DB? | covered by #1 — AC-1 checks the test DB directly, not through rspec |
| q3 | open q | AC-1, AC-3, AC-4 and AC-5 were never seen failing for the behaviour they assert | accepted as a light-mode limit: there is no skeleton to break yet. AC-5 is itself three negative cases of `check`. AC-2/AC-8 were checked against fakes. Stage 4 sees each AC run for real |
