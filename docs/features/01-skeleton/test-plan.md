# Test plan — 01-skeleton

**Status:** red (revision 2 — spec revision 2: repo-relative coverage paths, no `codecov.yml`,
free port for `bin/et up`)
**Mode:** light — smoke checks from the host shell instead of feature specs
([pipeline.md](../../pipeline.md#light-mode-roadmap-step-1-only))

## How to run

`spec/smoke/skeleton.sh [all | AC-1 … AC-8]` — a plain bash 3.2 script (macOS `/bin/bash`, no
host Ruby). It prints one `ok` / `FAIL` line per check, keeps logs on failure and exits 1 if any
check fails. It unsets `CI`, `RAILS_ENV`, `ET_PORT` and `COMPOSE_FILE` first.

- No arguments = AC-2, AC-4, AC-5, AC-6, AC-7, AC-8 (non-destructive).
- AC-1 and AC-3 run only when named or with `all`: they reset to the spec's **fresh state**
  first (`docker compose down -v`, `docker rmi event-tickets-dev` — `postgres:17` stays — then
  `git clone` of HEAD into a temp dir) and run in that clone. A guard refuses to run `down`
  unless `docker-compose.yml` has `name: event-tickets`, because `docker compose` otherwise
  searches parent directories.
- AC-3 holds ports with background `nc -lk 127.0.0.1 <port>` (macOS BSD `nc`) and kills them on
  exit. It computes `<P>` with `nc -z`, not with `bin/et`'s probe.
- AC-5 edits two files in the working copy for a moment and restores them from a backup on exit
  (also on Ctrl-C).
- AC-4 parses `coverage/coverage.json` with `jq` (`/usr/bin/jq` on macOS 15+).
- AC-6 and AC-7 call `gh` / the network, so they go green only after T6.

The three RSpec smoke examples (AC-4) are ordinary specs, run by `bin/et check`.

**Contract the script relies on** (from the spec, made concrete for stage 4):
- `bin/et help` lists one subcommand per line as `  <name> [args]  <description>` — two-space
  indent, then the name, then at least one more word. Other usage lines must not start with two
  spaces and a lowercase word.
- `bin/et up` prints `App: http://127.0.0.1:<port>` as its **last stdout line**; its stderr has
  only compose's progress lines (`Container …`, `Network …`, `Volume …`, `Image …`).
- `bin/et check` prints the step headers `==> rubocop`, `==> brakeman`, `==> bundler-audit`,
  `==> rspec`.
- `docker-compose.yml` has a top-level `name: event-tickets`. `bin/et` leaves `COMPOSE_FILE`
  alone, so AC-3 can add an override from `$WORK` that sets the `css` command to
  `["sleep", "infinity"]`.
- `CLAUDE.md`'s Commands section names subcommands as backticked `` `bin/et <name>…` ``. Every
  such name must be a real subcommand, and every subcommand must be named.

## Spec deviation (for the user)

AC-3 says "`up` prints nothing on stderr (no probe noise)". Taken literally it cannot pass:
`docker compose up -d --wait` writes its progress (` Container event-tickets-db-1 Healthy`) to
stderr. Checked 2026-11-29 with `docker compose up -d --wait db`: stdout was empty and stderr
had three `Container …` lines. The check tests the parenthesis instead. Every stderr line must
be a compose progress line, so a `Connection refused`, a `/dev/tcp` error or any other `bin/et`
output fails it (`no_probe_noise`, spec/smoke/skeleton.sh:189). The other option is for
`bin/et up` to send compose's stderr to stdout, but that hides compose errors from stderr. Not
chosen: the spec does not ask for it. Recorded as a second occurrence in
[the tool-output lesson](../../lessons/2026-11-29-verify-tool-output-assumptions.md).

## AC → checks

T1–T3 and most of T4/T5 are already built (commits `f6e9436`…`efbfb89`). So this red run is
partial by design. The checks for revision-2 behaviour and for tasks not yet done are red. The
checks for built tasks are green and stay in as regression guards. Light mode on the first run
(`af1d4f5`) had all 8 ACs red before the skeleton existed.

| AC | Spec | Level | Red reason |
|---|---|---|---|
| AC-1 | spec/smoke/skeleton.sh:226 (`ac1`) | smoke, fresh clone | **red, 1 check** — the `db` healthcheck is still `pg_isready -U postgres` without `-h 127.0.0.1` (expected: T3a missing). The rest is green (T1–T3 built): fresh state, image built in the run, dev + test DB on 17.x, `RAILS_ENV` forwarded, second `setup` exits 0 |
| AC-2 | spec/smoke/skeleton.sh:254 (`ac2`) | smoke | **green** (T3 built) |
| AC-3 | spec/smoke/skeleton.sh:296 (`ac3`), :362 (`ac3_port_cases`), :430 (`ac3_unhealthy`) | smoke, fresh clone | **red, 33 checks** — `bin/et up` has no port selection (expected: T3a missing). Compose binds the fixed `127.0.0.1:3000`, which another project holds (`Bind for 0.0.0.0:3000 failed: port is already allocated`), so `up` fails. It prints no `App: http://127.0.0.1:3002` line. `ET_PORT` is not validated (`abc` / `0` / `65536` / `08` reach compose and start `db`/`css`), and there is no `No free port` message. `ET_PORT=3003` is ignored (the bind fails on 3000, not on the port asked for). The unhealthy case fails on the bind after 3 s, before the wait timeout matters. Green already: `db` unpublished, `down`, "nothing running", the held-`ET_PORT` "bind error" wording (from the 3000 bind; the new "on port E" check is red) |
| AC-4 | spec/smoke/skeleton.sh:448 (`ac4`) | smoke | **red, 1 check** — the `spec/spec_helper.rb` comment still says `codecov.yml maps its /rails/ container paths` (expected: T4 comment fix missing). The other 9 are green, including the `jq` checks: 5 `app/…` keys, none starting with `/` |
| AC-4 | spec/requests/health_spec.rb:4, spec/smoke/environment_spec.rb:4, :10 | request / RSpec smoke | **green** — run by `bin/et check` (T4 built) |
| AC-5 | spec/smoke/skeleton.sh:480 (`ac5`) | smoke | **green** (T5 built): all three cases as now written, including the 15 × `puts` method, fail `check` for the stated reason. The focused-run gate works in both directions. T5's "run the three AC-5 cases" is done by this run |
| AC-6 | spec/smoke/skeleton.sh:549 (`ac6`) | smoke + `gh` | **red, 13 checks** — `ci.yml` is still the generated one: no bake/`type=gha`/`load: true`/`targets: web`, no `bin/et`, no Codecov, `ruby/setup-ruby`, no PR-only cancel. `denysc4/event-tickets` does not exist: no PR checks, no red-proof run (expected: T6 missing). The no-`codecov.yml` check is green: none was ever added. The strict trigger line is green too, because the generated `ci.yml` already has exactly `pull_request` + push to `main` |
| AC-7 | spec/smoke/skeleton.sh:602 (`ac7`) | smoke + network | **red, 10 checks** — `README.md` is the `rails new` one, and the CI badge URL 404s (expected: T7/T6 missing). The Codecov badge check is green and cannot be red: Codecov serves an "unknown" SVG with 200 for any repo, so that check only guards the URL's form |
| AC-8 | spec/smoke/skeleton.sh:625 (`ac8`) | smoke | **red, 13 checks** — the Commands section has no `ET_PORT`, and both it and `bin/et help` say `http://localhost:3000` (expected: T3a missing). `project.md` still says Ruby 3.4 and has the old CI / Local run bullets, and ADR 0001 is not `accepted` (expected: T8 missing). The subcommand-names, `Gemfile` and "Not available yet" checks are green (T3 built) |

Red runs on 2026-11-29, `spec/smoke/skeleton.sh all`, with a real fresh state each time
(`down -v`, `docker rmi event-tickets-dev`, rebuild in a clone):
- first run → `189 checks, 63 failed`;
- after the harness fixes below and the skeptic round → **`198 checks, 71 failed`**, exit 1.
  Every failure has the reason in the table (per AC: 1 / 0 / 33 / 1 / 0 / 13 / 10 / 13).

Fixed after the first run, then re-checked:
- `ports_of` used `docker ps -q`, which ignores `--format`. The web-port check could never pass,
  and `db publishes no port` passed on container ids. The bug was there before this revision.
  It now runs `docker ps` without `-q` (checked: `db` → `5432/tcp`).
- The `lacks` argument order in AC-4 was swapped. `spec/smoke/skeleton.sh AC-4` → `10 checks,
  1 failed` (the comment).
- `command -v` printed to stdout.
- New check: an `ET_PORT=<P>` bind failure names `<P>`. Checked against the run's log: it matches
  `:3000`, not `:3002` → red, as intended.

### What each AC checks

- **AC-1** — a static regression guard: the `db` healthcheck is
  `pg_isready … "-h", "127.0.0.1"` (the T3a fix; the socket-probe race is too intermittent for
  `setup` to show). Before `setup`, the `event-tickets-dev` image is missing (the fresh state's
  `docker rmi` worked). `setup` exits 0, after which the image exists, so it was built in this
  run. A runner prints `Rails.env`, `current_database` and `SHOW server_version`. Plain, it must
  print `development event_tickets_development 17.x`. With `RAILS_ENV=test` it must exit 0 and
  print `test event_tickets_test 17.x`. That proves the test DB exists **and** that `bin/et`
  forwards `RAILS_ENV`: without forwarding, the test call would answer from the dev DB. A second
  `setup` exits 0.
- **AC-2** — `help` → exit 0, nothing on stderr, and stdout lists **exactly** the 14 approved
  subcommands, each with a description. No arguments and `frobnicate` → exit 1, usage on stderr,
  nothing on stdout. These three run with a stub `docker` first on `PATH` that leaves a marker
  file when called: the marker must not appear. A stub self-test (`bin/et rspec` must call the
  stub) proves that check can fail. Each of the 13 other subcommands, run with
  `DOCKER_HOST=unix:///nonexistent`, must exit 1 with only the line `Docker is not running`.
- **AC-3** — `<P>` = the lowest port in 3000–3009 where `nc -z 127.0.0.1` fails (3002 on this
  machine on 2026-11-29: Docker Desktop publishes `*:3000` and `*:3001` for another project).
  `tailwind.css` is absent before `up` (fresh clone, so only the watcher can create it).
  - *Happy path.* `up` exits 0, and at that moment `web` and `css` are already healthy (no retry
    loop). The last stdout line is exactly `App: http://127.0.0.1:<P>`, and stderr has only
    compose progress. `GET http://127.0.0.1:<P>/up` → 200. `docker ps` shows `web` publishing
    `127.0.0.1:<P>->3000/tcp` with nothing on `0.0.0.0` / `[::]`, and `db` publishing no port.
    `tailwind.css` is non-empty. A second `up` exits 0 and prints the same `<P>`: without the
    reuse step the probe would find `web` on `<P>` and print `<P>+1`. Then `ET_PORT=E up`, where
    E is a free port in 3001–3009 other than `<P>`, so never the old fixed 3000. It must print
    exactly `App: http://127.0.0.1:E`, answer `/up` 200 on E and publish only `127.0.0.1:E`: a
    valid `ET_PORT` is used as is and wins over the reuse step. After `down`, no
    `event-tickets` container runs and `curl` fails.
  - *Port cases.* Each starts with `down` plus a "nothing running" check, and `<P>` is
    recomputed after it. `hold` succeeds only if its own `nc` is alive. (1) `<P>` held →
    exit 0, the printed port is above `<P>` and answers `/up` 200. Skipped, with a `MANUAL`
    line, when `<P>` = 3009. (2) `ET_PORT=E` with E held → non-zero, the log has
    `address already in use` / `port is already allocated`, and the failed bind names `:E`
    (Docker Desktop writes `Bind for 0.0.0.0:<port>` even for a loopback publish). (3) `ET_PORT` = `abc`, `0`,
    `65536`, `08` → exit 1, the exact message on stderr, nothing running. (4) `ET_PORT=` (empty)
    → exit 0 and prints `<P>`, the same as unset. (5) Every free port in 3000–3009 held → exit
    1, `No free port in 3000-3009` and `ET_PORT` on stderr, nothing running.
  - *Unhealthy case.* The CSS built earlier is deleted, otherwise `test -s` would pass on the
    stale file. The override `$WORK/css-never-healthy.yml` comes in through
    `COMPOSE_FILE=docker-compose.yml:<override>`. It sets the `css` command to
    `["sleep", "infinity"]` and `healthcheck.start_period: 300s`, so `css` stays `starting` and
    only the 120 s `--wait-timeout` can end the wait. → `up` exits non-zero, not on a port bind,
    after 115–150 s, and `git diff` shows the tracked `docker-compose.yml` unchanged.
- **AC-4** — `bin/ci` and `config/ci.rb` are gone. `check` exits 0, the four headers appear in
  order, RSpec reports ≥ 3 examples, 0 failures and nothing pending, and `coverage/coverage.json`
  is rewritten (deleted first). Its `.coverage` keys, parsed with `jq`, include `app/…` files
  and none starts with `/`. Those paths are there because the `rails` profile tracks `app/`, so
  they do not prove eager loading. Eager loading is checked directly:
  `CI=true RAILS_ENV=test rails runner` → `eager_load=true`. The `spec/spec_helper.rb` comment
  no longer mentions `codecov.yml` or `/rails/` (T4).
- **AC-5** — (1) the `'single quotes'` method → non-zero exit, the output names
  `Style/StringLiterals`, `==> rubocop` appears, and none of the later headers do. (2)
  `expect(1).to eq(2)` → non-zero exit with `1 failure` after `==> rspec`. (3) the spec's
  `smoke_uncovered` (15 × `puts "line N"`, RuboCop-clean, checked with `bin/et rubocop --stdin`)
  → non-zero exit, `==> rspec` appears, `0 failures` after it (it failed on coverage, not on lint
  or a test), and `below the expected minimum coverage (90.00%)`, which pins the threshold value.
  With the same low coverage, a focused `bin/et rspec health_spec.rb` exits 0 with `CI` unset and
  non-zero with `CI=true`, plus the message. That shows the gate is keyed on `CI` in both
  directions. A clean-tree focused run cannot show this: eager loading covers the skeleton's
  `app/` at ~100% either way. A focused `bin/et rspec spec/requests/health_spec.rb` with `CI`
  unset gives exit 0, `1 example, 0 failures`, and no coverage message.
- **AC-6** — static: `name: CI`. The triggers are parsed as YAML in the container
  (`bin/et rails runner`), not grepped. The whole line must be
  `triggers=pull_request,push push=branches:main`: no extra trigger, no extra push filter.
  Then: cancelling only for `pull_request`, steps in order (bake → `bin/et setup` →
  `bin/et check` → Codecov), the `type=gha` cache with `load: true` and `targets: web` (so
  `bin/et setup` reuses the built image), `coverage/coverage.json` uploaded with
  `disable_search: true` and `fail_ci_if_error: false`, no `ruby/setup-ruby` left in any
  workflow, and no Codecov config file (`codecov.yml`, `.codecov.yml`, `.yaml` variants, root or
  `.github/`). Remote: on `gh pr checks feat/01-skeleton`, every check of the `CI` workflow is
  `pass` (Codecov statuses are ignored, so they cannot turn AC-6 red). A `CI` run on
  `chore/ci-red-proof` concluded `failure`, and its failed log contains `1 failure` (red because
  of the injected example, not infrastructure). That PR is closed and its branch deleted.
  **Manual:** the Codecov page for the PR head SHA lists `app/` files. The script prints the URL.
- **AC-7** — the first heading names the project, and the README is not the `rails new` text.
  Both badges use the exact URLs from the spec, each wrapped in a link, and each URL returns 200
  with an `<svg` body. The Quickstart has `Docker`, `bin/et setup`, `bin/et up` and
  `http://127.0.0.1:3000`, and there are links to `docs/`. **Manual:** read the pitch paragraph.
- **AC-8** — the `bin/et <name>` names inside backticked spans of `CLAUDE.md`'s Commands section
  equal `bin/et help`'s names. The section mentions `Gemfile` + `bin/et setup` and `ET_PORT`,
  and no longer says "Not available yet". Neither the section nor `bin/et help` has a
  `localhost:` / `127.0.0.1:` / `0.0.0.0:` URL with a port. `project.md` has Ruby 4.0 and no
  Ruby 3.4. Its CI bullet has `bin/et check`, Docker and Codecov, and no "service container".
  Its Local run bullet has `bin/et setup` and `bin/et up`, with no `docker compose up` and no
  `bin/setup`. ADR 0001 is `**Status:** accepted`.

### Harness self-check (not committed)

First revision (still valid for AC-2/AC-8). Besides the red run, the checks were run against fakes in a scratch copy, to show they can both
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

Revision 2: the case-3 method (15 × `puts`) was injected into a scratch copy of
`application_helper.rb`. `bin/et rubocop --stdin` reported no offenses, so the chain reaches
rspec. macOS `nc -lk 127.0.0.1 <port>` keeps listening after `nc -z` probes, and kill frees the
port.

## Invariant tests

- _none_. The spec leaves every invariant untouched: no seats, check-ins, money, QR tokens or
  jobs in this step. There is no concurrency claim, so there is no thread spec. Steps 4–6
  depend on Postgres 17 (constraints, row locks), and that is pinned by
  `spec/smoke/environment_spec.rb:4`.

## Notes for stage 4

- AC-6's trigger check needs Docker (`bin/et rails runner`), which is fine: AC-6 runs after
  T6, when the skeleton exists.
- **AC-3 "~130 s".** `up --wait` may return as soon as Docker marks `css` unhealthy
  (`start_period` 20 s + 15 retries × 2 s ≈ 50 s), before the 120 s `--wait-timeout`. The check
  accepts 20–150 s: it must wait for health, bounded by the timeout.
- **AC-3 on this machine:** `<P>` is 3002 today (3000/3001 are held by another project's
  containers), so the happy path already covers "skip taken ports". The "`<P>` held" case then
  expects 3003 or higher.
- **AC-3 stderr:** see *Spec deviation*. Compose's progress lines are allowed, nothing else. The
  allow-list (`Container|Network|Volume|Image`) comes from a `db`-only `up`. If a successful full
  `up` prints another compose line, add that word to the list on purpose and say so. Do not
  loosen the regex in general.
- `bin/et` runs on the macOS host, so it has to work on bash 3.2 (no `mapfile`, no associative
  arrays, no `${x,,}`). AC-2 runs it with `/usr/bin/env bash` from the host and catches this.
- T9 = `spec/smoke/skeleton.sh all`, which is the only way AC-1/AC-3 run (destructive).

## Skeptic review

### Revision 2
**Verdict:** LGTM (7 minor, 3 open questions) — no re-run needed

| # | Severity | Finding | Resolution |
|---|---|---|---|
| 1 | minor | `ET_PORT` is never tested with a valid free port. With `<P>` = 3000 the "bind is on the port asked for" check cannot tell `ET_PORT` from the old fixed 3000 | accepted — new happy-path step: E = a free port in 3001–3009 other than `<P>` (never 3000). `ET_PORT=E up` while `web` runs on `<P>` → exactly `App: http://127.0.0.1:E`, `/up` 200, `web` on `127.0.0.1:E` only. That also proves `ET_PORT` wins over the reuse step. The held-`ET_PORT` case uses E |
| 2 | minor | The unhealthy case passes without `--wait-timeout 120`: `css` turns unhealthy after ~50 s | accepted — the override also sets `healthcheck.start_period: 300s` (checked with `docker compose config`: the merge keeps the real `test -s` probe), so `css` stays `starting` and only the timeout ends `--wait`. Window now 115–150 s. Plus a check that it was not a port-bind failure |
| 3 | minor | The trigger check is a substring match and misses extra triggers | accepted — the runner prints `triggers=<sorted keys> push=<push keys>:<branches>` and `grep -qx` needs `triggers=pull_request,push push=branches:main` |
| 4 | minor | The T3a `db` healthcheck fix (`-h 127.0.0.1`) has no check | accepted — static regression guard in AC-1 (grep in `docker-compose.yml`). The race is too intermittent for `setup` to show |
| 5 | minor | The stderr reading is not in the spec, and the allow-list never saw a full successful `up` | partly — amending an approved AC is the user's call: put to the user in the handoff. The allow-list stays strict; stage 4 adds a compose line to it only on purpose (Notes for stage 4) |
| 6 | minor | `<P>` is computed once and reused minutes later; `hold` passes when anything listens | accepted — `<P>` is recomputed after each `down` in the port cases. `hold` also requires its own `nc` to be alive (`kill -0`) |
| 7 | minor | The layer-cache check does not show the cached image is used | accepted — also grep `load: true` and `targets: web` in `ci.yml`. The `Building web` log check stays out: a cache miss is slow, not wrong (spec, Approach) |
| q1 | open q | Spec revision for the stderr rule vs `bin/et up` sending progress to stdout | → user (handoff) |
| q2 | open q | AC-4 counts ≥ 3 examples, not the two environment examples by name | rejected — the three example files are static and reviewed. A rename or deletion shows in the diff, and the count drops below 3 when one is deleted |
| q3 | open q | Should AC-7 say the Codecov badge is proven only via AC-6's manual page check? | accepted as a note — the AC table already says the badge check cannot be red |


### Revision 1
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
