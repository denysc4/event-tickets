# Test plan — 01-skeleton

**Status:** green (2026-11-30, `/et-code` after T8a `9f391b5` and T8b `517a530`: T9's
`spec/smoke/skeleton.sh AC-1 AC-3` from a fresh state → `121 checks, 0 failed`; the default run
(AC-2, AC-4–AC-8) → `129 checks, 0 failed`; `bin/et check` exit 0, 3 examples, line coverage
10 / 10 (100%); PR #1 CI `pass`. Revision 4 — spec revision 4: `bin/et up` health post-check, T8b, four AC-3
post-check cases, `up [flags]`. Revision 3 — spec revision 3: AC-3 project name case,
`COMPOSE_PROJECT_NAME` unset, AC-3 stderr wording. Revision 2 — spec revision 2: repo-relative coverage paths, no
`codecov.yml`, free port for `bin/et up`)
**Mode:** light — smoke checks from the host shell instead of feature specs
([pipeline.md](../../pipeline.md#light-mode-roadmap-step-1-only))

## How to run

`spec/smoke/skeleton.sh [all | AC-1 … AC-8]` — a plain bash 3.2 script (macOS `/bin/bash`, no
host Ruby). It prints one `ok` / `FAIL` line per check, keeps logs on failure and exits 1 if any
check fails. It unsets `CI`, `RAILS_ENV`, `ET_PORT`, `COMPOSE_FILE` and `COMPOSE_PROJECT_NAME`
first. The last one matters most: compose lets it override the file's `name:`, so an exported
value would aim the fresh state's raw `down -v` at another project's volumes.

- No arguments = AC-2, AC-4, AC-5, AC-6, AC-7, AC-8 (non-destructive).
- AC-1 and AC-3 run only when named or with `all`: they reset to the spec's **fresh state**
  first (`docker compose down -v`, `docker rmi event-tickets-dev` — `postgres:17` stays — then
  `git clone` of HEAD into a temp dir) and run in that clone. A guard refuses to run `down`
  unless `docker-compose.yml` has `name: event-tickets`, because `docker compose` otherwise
  searches parent directories.
- AC-3 holds ports with background `nc -lk 127.0.0.1 <port>` (macOS BSD `nc`) and kills them on
  exit. It computes `<P>` with `nc -z`, not with `bin/et`'s probe.
- AC-3's project name case runs `bin/et` with `COMPOSE_PROJECT_NAME=et-smoke-other`, a made-up
  name. Afterwards it removes that project's containers and volumes with an explicit
  `docker compose -p et-smoke-other … down -v`, checks that nothing is left, and tries again on
  exit. The shared `event-tickets-dev` image stays.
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

## Spec deviation (resolved in spec revision 3)

Revision 2 of this plan flagged it; the user decided it in spec revision 3, which now says
what `no_probe_noise` already checks. Kept here for the history.

AC-3 said "`up` prints nothing on stderr (no probe noise)". Taken literally it cannot pass:
`docker compose up -d --wait` writes its progress (` Container event-tickets-db-1 Healthy`) to
stderr. Checked 2026-11-29 with `docker compose up -d --wait db`: stdout was empty and stderr
had three `Container …` lines. The check tests the parenthesis instead. Every stderr line must
be a compose progress line, so a `Connection refused`, a `/dev/tcp` error or any other `bin/et`
output fails it (`no_probe_noise`, spec/smoke/skeleton.sh:197). The other option is for
`bin/et up` to send compose's stderr to stdout, but that hides compose errors from stderr. Not
chosen: the spec does not ask for it. Recorded as a second occurrence in
[the tool-output lesson](../../lessons/2026-11-29-verify-tool-output-assumptions.md).

## AC → checks

Revision 4. T1–T8 are built (commits `f6e9436`…`9ca482a`). T8a (`bin/et` unsets
`COMPOSE_PROJECT_NAME`), T8b (the health post-check and `up [flags]`, spec revision 4) and T9
are not. So the red checks are the project name case (T8a), the five post-check cases and the
`up [flags]` help line (T8b), plus the unhealthy case whenever compose exits 0 at the timeout.
The rest is green and stays as regression guards. Light mode on the first run (`af1d4f5`) had all 8 ACs red before the skeleton existed. The revision-2
red run (`96023a0`) had 71 of 198 checks red for T3a–T8.

| AC | Spec | Level | Red reason |
|---|---|---|---|
| AC-1 | spec/smoke/skeleton.sh:236 (`ac1`) | smoke, fresh clone | **green** (T1–T3a built). The new `RAILS_ENV=test bin/et setup` checks (:266–:278) are a regression guard: `bin/et setup` has named `RAILS_ENV=development` since T3 (`8959dc2`). Shown able to fail, see *Harness self-check* |
| AC-2 | spec/smoke/skeleton.sh:282 (`ac2`) | smoke | **red, 1 check**: `bin/et help` lists `up [args]`, not `up [flags]` (expected: T8b missing). The rest is green (T3 built) |
| AC-3 | spec/smoke/skeleton.sh:326 (`ac3`), :399 (`ac3_port_cases`), :488 (`ac3_project_name`), :528 (`ac3_unhealthy`), :554 (`ac3_no_healthcheck`), :570 (`ac3_web_no_healthcheck`), :588 (`ac3_still_starting`), :611 (`ac3_now_unhealthy`), :632 (`ac3_ps_fails`), :666 (`ac3_oneoff_running`) | smoke, fresh clone | **red, 24 checks.** *Project name case, 7* (expected: T8a missing): `bin/et` passes `COMPOSE_PROJECT_NAME` on to compose. With `et-smoke-other` exported, `up` creates `et-smoke-other_default`, `et-smoke-other_{bundle,pgdata}` and `et-smoke-other-{db,web,css}-1`. The new, empty bundle volume fails the `css` mount (`failed to mkdir …/et-smoke-other_bundle/_data/ruby: file exists`), so `up` exits 1, nothing runs under `event-tickets`, and `et-smoke-other` containers exist (`Created`). The second `up` also goes to `et-smoke-other` and prints no port. `rails runner` fails there with `Database not found`. *Post-check cases, 15* (expected: T8b missing): css without healthcheck 3, web without healthcheck via `ET_PORT` 3, still starting 3, now unhealthy 3, ps fails 3. Compose returns 0, and `bin/et up` exits 0 and prints `App: http://127.0.0.1:3002`: at once, after `--wait=false` (~2 s, `Starting`/`Started`), on the running stack with `css` `unhealthy`, or with every `compose ps` failing. *Unhealthy case, 2 in this run* (exit and no `App:`): compose exited 0 at the timeout again, see *Compose wait timeout*; T8b turns it green. Green: the one-off guard, "left running", "first failure only", "web not reported", the port cases, the happy path and stderr (T3a built) |
| AC-4 | spec/smoke/skeleton.sh:684 (`ac4`) | smoke | **green** (T4/T5 built) |
| AC-4 | spec/requests/health_spec.rb:4, spec/smoke/environment_spec.rb:4, :10 | request / RSpec smoke | **green**, run by `bin/et check` |
| AC-5 | spec/smoke/skeleton.sh:716 (`ac5`) | smoke | **green** (T5 built) |
| AC-6 | spec/smoke/skeleton.sh:785 (`ac6`) | smoke + `gh` | **green** (T6/T6a built); manual: the Codecov page |
| AC-7 | spec/smoke/skeleton.sh:838 (`ac7`) | smoke + network | **green** (T7 built); manual: the pitch |
| AC-8 | spec/smoke/skeleton.sh:861 (`ac8`) | smoke | **green** (T3a/T8 built) |

Red runs on 2026-11-30, each from a real fresh state (`down -v`, `docker rmi
event-tickets-dev`, rebuild in a clone):
- `spec/smoke/skeleton.sh all` → `212 checks, 2 failed`, exit 1. The 2 failures were
  "`up` exits 0" and "db, web and css run under `event-tickets`". The "no `et-smoke-other` container" check passed by accident:
  it filtered running containers, and the obeying `bin/et` left them `Created`. The harness
  cleanup also left `et-smoke-other-web-1` and `et-smoke-other_bundle` behind, and the
  `/dev/null` redirect hid why.
- Harness fixed: `containers_of` uses `docker ps -a`. The removal logs to
  `remove-other-project.log`, a hygiene check needs no container or volume of `et-smoke-other`
  left, and the `EXIT` trap retries until that check passes.
- `spec/smoke/skeleton.sh AC-3` → `72 checks, 4 failed`, exit 1: the three project name
  checks, as intended, and the unhealthy case below. The hygiene check passed: nothing of
  `et-smoke-other` was left.
- Skeptic round (revision 3) added the project name `rails runner` checks and the
  css-without-healthcheck case. `spec/smoke/skeleton.sh AC-3` → **`79 checks, 8 failed`**,
  exit 1. Per case: project name 5 (T8a), css without healthcheck 3 (T8b), nothing else. The
  unhealthy case exited non-zero at 123 s. The hygiene check passed, and afterwards
  `docker ps -a` / `docker volume ls` showed 0 containers and 0 volumes of `et-smoke-other`.
- Skeptic round 2 added the web mirror case, the second `up` under the other project name and
  the test-DB-dropped precondition. `spec/smoke/skeleton.sh AC-1 AC-3` →
  **`99 checks, 13 failed`**, exit 1. AC-1 had 0 failures, including the new precondition.
  AC-3 had 13: project name 7 (T8a), css without healthcheck 3 and web without healthcheck 3
  (T8b). The unhealthy case exited non-zero at 123 s, and 0 containers and 0 volumes of
  `et-smoke-other` were left. AC-2 and AC-4–AC-8 are unchanged since the `all` run: 0 failures.
- Revision 4 (spec revision 4 approved) added `ac3_still_starting`, `ac3_oneoff_running`, the
  unhealthy case's no-`App:` check and AC-2's `up [flags]` check.
  `spec/smoke/skeleton.sh all` → **`237 checks, 17 failed`**, exit 1. Per AC:
  1 / 1 / 16 / 0 / 0 / 0 / 0 / 0. AC-2: `up [flags]` (T8b). AC-3: project name 7 (T8a), post-check
  cases 9 (T8b). The one-off case was green, as a guard should be today: its `compose run`
  container was up and `bin/et up` printed `App: http://127.0.0.1:3002`. The unhealthy case
  exited non-zero at 123 s with no `App:` line. Afterwards 0 containers and 0 volumes of
  `et-smoke-other` and 0 one-off containers were left.
- Skeptic round 1 (revision 4) added `ac3_now_unhealthy`, `ac3_ps_fails`, `ET_PORT` on the web
  case, "first failure only", "left running", and `sleep infinity` plus a re-check for the
  one-off. `spec/smoke/skeleton.sh AC-2 AC-3` → **`158 checks, 25 failed`**, exit 1. AC-2: 1
  (T8b). AC-3: 24, which is project name 7 (T8a), post-check cases 15 (T8b) and the unhealthy
  case 2. In that run compose exited **0** at the timeout again (no `application not healthy`
  line, `App:` printed), so the new no-`App:` check caught it. That makes it about 2 in 7
  observations. *Now unhealthy* reached its state: `css` `unhealthy` and `web` healthy within
  60 s; the first `up` failed with `container event-tickets-css-1 is unhealthy`, and the second
  `up --wait=false` exited 0. That answers the skeptic's question: Compose v5.0.2 returns 0 and
  leaves the running stack alone. 0 containers and volumes of `et-smoke-other` and 0 one-offs
  were left. AC-1 and AC-4–AC-8 are unchanged since the `all` run (0 failures).

### Compose wait timeout (for stage 4 and the user)

AC-3's unhealthy case: in the first run, `bin/et up` exited non-zero after 125 s with
`application not healthy after 2m0s`. In the second run, with the same override and setup, it
exited **0** after 123 s. Compose printed no timeout line and no `css … Healthy`, and `bin/et`
printed `App: http://127.0.0.1:3002`. Docker Compose v5.0.2, Engine 29.2.1. So
`up -d --wait --wait-timeout 120` sometimes exits 0 when the timeout expires. In that case
`bin/et up` breaks AC-3 ("returns only after both `web` and `css` are healthy") without any
`bin/et` bug: `set -e` cannot see an exit code of 0. The check is right and stays as is.
Repeated three times with raw `docker compose` (no `bin/et`, same override, `ET_PORT=3002`):
each time it exited 1 after 123 s with `application not healthy after 2m0s`. That makes
**1 exit-0 out of 5 observations**: intermittent, a compose behaviour, not a harness bug. A
later run (revision 4, `AC-2 AC-3`, 2026-11-30) saw it again, so it is about **2 in 7**. The
`all` runs in between exited non-zero.

**Decided by the user on 2026-11-30: option A.** It goes to spec revision 4 as T8b, through
`/et-spec` → `/et-critique`, because it changes the spec's `up` step and `bin/et`, a pipeline
file (lesson paragraph in the same commit). When compose returns 0, `bin/et up` checks that `web`
and `css` both report `healthy` (`docker compose ps --format '{{.Health}}' <service>`). If one
does not, it exits 1 with `<service> is not healthy` on stderr and prints no URL. The unhealthy
case then holds whichever way compose exits. **Spec revision 4 (approved 2026-11-30)** has the
details: plain `ps`, never `-a`; `web` first, the first failure reported; `|| h=""` so a failing
`ps` reaches the message; `up [flags]` only.

Its red check cannot rest on the 1-in-5 timeout. `ac3_no_healthcheck` (spec/smoke/skeleton.sh:552)
reproduces "compose returned 0 but `css` is not healthy" every time. An override gives `css`
`command: ["sleep", "infinity"]` and `healthcheck: disable: true`, so compose counts the running
container as ready and `--wait` returns 0 at once. `bin/et up` must still exit 1 with
`css is not healthy` on stderr and no `App:` line. AC-3 already requires this ("returns only
after both `web` and `css` are healthy"), so it is not a new AC. `ac3_web_no_healthcheck`
is the mirror case for `web`, so a post-check of only one service fails. Both no-healthcheck
cases hit only the empty-`Health` branch. `ac3_still_starting` covers `starting`, the state the
real exit-0 timeout leaves. Both services sleep with their real probes and a 300 s start
period, and `bin/et up --wait=false` makes compose return 0 at once. `ac3_oneoff_running` keeps
the post-check off one-off containers. The message is spec revision 4's
`<service> is not healthy (bin/et logs <service>)`, and the checks match its prefix.

Not chosen: (B) accepting the case as flaky and re-running AC-3 in T9, which would hide a
`bin/et up` that claims success on an unhealthy stack. A retry in the smoke script was rejected
for the same reason.

### What each AC checks

- **AC-1** — a static regression guard: the `db` healthcheck is
  `pg_isready … "-h", "127.0.0.1"` (the T3a fix; the socket-probe race is too intermittent for
  `setup` to show). Before `setup`, the `event-tickets-dev` image is missing (the fresh state's
  `docker rmi` worked). `setup` exits 0, after which the image exists, so it was built in this
  run. A runner prints `Rails.env`, `current_database` and `SHOW server_version`. Plain, it must
  print `development event_tickets_development 17.x`. With `RAILS_ENV=test` it must exit 0 and
  print `test event_tickets_test 17.x`. That proves the test DB exists **and** that `bin/et`
  forwards `RAILS_ENV`: without forwarding, the test call would answer from the dev DB. A second
  `setup` exits 0. *Revision 3:* `RAILS_ENV=test bin/et setup` must still prepare the development
  DB (Approach: both `db:prepare` calls name their env, so a forwarded `RAILS_ENV=test` cannot
  skip development). `bin/et rails db:drop` drops both DBs first, and a dev runner that fails
  afterwards proves the drop worked. Then `RAILS_ENV=test bin/et setup` exits 0 and both runners
  answer from their own DB again. A plain `bin/rails db:prepare` in the chain would run in the
  forwarded test env and leave `event_tickets_development` missing.
- **AC-2** — `help` → exit 0, nothing on stderr, and stdout lists **exactly** the 14 approved
  subcommands, each with a description. *Revision 4:* `up` is listed as `up [flags]` (T8b). No arguments and `frobnicate` → exit 1, usage on stderr,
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
  - *Project name case (revision 3).* It runs between the port cases and the unhealthy case and
    starts with `down` plus "nothing running". No `et-smoke-other` container may exist
    beforehand. Then `COMPOSE_PROJECT_NAME=et-smoke-other bin/et up` must exit 0, `db`, `web` and
    `css` must each run under `com.docker.compose.project=event-tickets`, and no container of
    `et-smoke-other` may exist **in any state**. `docker ps -a`: in the first red run the obeying
    `bin/et` left its containers `Created`, never running, so a running-only filter passed
    by accident. While the stack runs, `COMPOSE_PROJECT_NAME=et-smoke-other bin/et rails
    runner` must answer `development event_tickets_development 17.x`, and still no `et-smoke-other`
    container may exist. That covers the `docker compose run` subcommands, so an `unset` placed
    only in the `up`/`down` branches fails. `bin/et down` with the same variable exported must
    exit 0 and leave nothing of either project. Then the harness removes `et-smoke-other` with an explicit `-p … down -v`,
    and a hygiene check needs no container and no volume of it left.
  - *css without healthcheck (revision 3, T8b).* After the unhealthy case, with `down` plus
    "nothing running" first. The override `$WORK/css-no-healthcheck.yml` sets the `css` command to
    `sleep infinity` and `healthcheck: disable: true`. `up` must exit 1 with `css is not healthy`
    on stderr and no `App:` on stdout, and the tracked `docker-compose.yml` must stay unchanged.
  - *web without healthcheck (revision 3, T8b).* The mirror case: `web` gets `healthcheck:
    disable: true`, and `css` is the real watcher, which rebuilds the CSS. `up` must exit 1 with
    `web is not healthy` on stderr and no `App:` on stdout, so a post-check of `css` alone fails.
  - *still starting (revision 4, T8b).* With `down` plus "nothing running" first, and the CSS
    deleted (it would pass `css`'s `test -s` probe). The override gives `web` and `css`
    `command: ["sleep", "infinity"]` and `healthcheck.start_period: 300s` with their real probes,
    so both stay `starting`. `bin/et up --wait=false` must exit 1 with `web is not healthy` on
    stderr (`web` is checked first) and no `App:` on stdout. A post-check that fails only on an
    empty `Health` passes the no-healthcheck cases, but it fails here.
  - *one-off running (revision 4, T8b).* With `down` first. `docker compose run --rm -T web
    sleep 120` runs in the background until a container labelled
    `com.docker.compose.oneoff=True` is up, within 60 s. Then `bin/et up` must exit 0 and print
    an `App:` URL. The one-off inherits `web`'s healthcheck and stays `starting`, so a T8b that
    uses `ps -a` fails this check. The one-off is removed afterwards, and again on exit.
  - *now unhealthy (revision 4, skeptic).* With `down` first and the CSS deleted. The override
    gives `css` `sleep infinity` and a probe that always fails (`["CMD", "false"]`,
    `start_period: 0s`, `interval: 1s`, `retries: 1`). A first `up` fails on `css`; its result
    is not checked. Once `css` is `unhealthy` and `web` healthy (≤ 60 s), `bin/et up
    --wait=false` on the running stack (port step 2, reuse) must exit 1 with
    `css is not healthy`, without `web is not healthy`, and with no `App:` line. A post-check that
    matches the substring `healthy`, or a deny-list of empty/`starting`, fails here.
  - *ps fails (revision 4, skeptic).* A `docker` wrapper first on `PATH` makes every
    `docker compose … ps …` call exit 1 and passes everything else to the real binary. On the
    normal stack, `bin/et up` must exit 1 with `web is not healthy` and no `App:` line. Without
    `|| h=""`, `set -e` would end `bin/et` with no message.
  - *Port sources.* The web no-healthcheck case runs with `ET_PORT` (step 1), *now unhealthy*
    reuses `web`'s port (step 2), and the rest probe (step 3).
  - *unhealthy case, revision 4.* It also requires no `App:` line in `up`'s output, so the
    exit-0 timeout path cannot pass. The stderr message is not pinned (spec AC-3).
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

Revision 4: in a scratch clone, the `up` branch of `bin/et` got a sketch of T8b:
`h=$(docker compose ps <flags> --format '{{.Health}}' "$s" 2>/dev/null) || h=""` for `web` and
`css`, then exit 1 unless `healthy`. The one-off case was run by hand both ways. With `ps -a`:
exit 1, `web is not healthy (bin/et logs web)` on a healthy stack, so the guard is red. With
plain `ps`: exit 0 and `App: http://127.0.0.1:3002`, so it is green. The guard tells the two
apart, and the spec's shape passes it.

Revision 3: in a scratch clone, the `setup` chain was changed to a plain `bin/rails db:prepare`.
Then `db:drop` and `RAILS_ENV=test bin/et setup` (exit 0) ran, and the dev runner failed with a
Rails stack trace: `event_tickets_development` was not prepared. So the AC-1 guard goes red on
the bug it is there for. With the real chain restored, it answered
`development event_tickets_development 17.12`.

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
  (`start_period` 20 s + 15 retries × 2 s ≈ 50 s), before the 120 s `--wait-timeout`. So the
  override also sets `start_period: 300s` (revision-2 skeptic finding #2), which keeps `css` in
  `starting`. The check accepts 115–150 s: only the timeout can end the wait.
- **AC-3 on this machine:** `<P>` is 3002 today (3000/3001 are held by another project's
  containers), so the happy path already covers "skip taken ports". The "`<P>` held" case then
  expects 3003 or higher.
- **AC-3 stderr:** see *Spec deviation*. Compose's progress lines are allowed, nothing else. The
  allow-list (`Container|Network|Volume|Image`) comes from a `db`-only `up`. If a successful full
  `up` prints another compose line, add that word to the list on purpose and say so. Do not
  loosen the regex in general.
- `bin/et` runs on the macOS host, so it has to work on bash 3.2 (no `mapfile`, no associative
  arrays, no `${x,,}`). AC-2 runs it with `/usr/bin/env bash` from the host and catches this.
- T9 = `spec/smoke/skeleton.sh all`, which is the only way AC-1/AC-3 run (destructive). It
  clones the committed HEAD, so commit T8a and T8b before T9: an uncommitted `bin/et` is not
  tested.
- **T8a:** unset `COMPOSE_PROJECT_NAME` in `bin/et` before the first compose call. The `docker
  info` check does not use compose, so the line can go after it but must come before `pick_port`
  (its `docker compose port web` also reads the project name). An `env -u` on each call would
  miss one.
- **T8b (spec revision 4):** the post-check runs after compose returns 0 and checks both `web`
  and `css` (`ac3_no_healthcheck`, `ac3_web_no_healthcheck`). Its `docker compose ps` call must
  not add stderr lines outside the compose allow-list, or `no_probe_noise` goes red.
- **AC-3 stderr:** spec revision 3 lists `Container|Network|Volume|Image`. The revision-3 red run
  saw only those words on a full successful `up` (T9 confirms it again).

## Skeptic review

### Revision 4 — round 1
**Verdict:** concerns (1 major, 5 minor, 2 open questions). Recomputed the same: not
`blocking`, so no re-run.

| # | Severity | Finding | Resolution |
|---|---|---|---|
| 1 | major | No case reaches `unhealthy` with compose returning 0. A substring match on `healthy` or a deny-list of empty/`starting` passes every test | accepted — `ac3_now_unhealthy`: `css` turns `unhealthy` (always-failing probe, 1 retry), `web` is healthy, and `up --wait=false` on the running stack → exit 1, `css is not healthy`, no `web` message, no `App:`. Red 3 of 3 today |
| 2 | minor | The one-off guard can pass vacuously (`sleep 120` may end during a slow `up`) and was never shown red | accepted — `sleep infinity`, plus a re-check that the one-off still runs after `up`. Self-check: a `ps -a` sketch makes it red, plain `ps` green (*Harness self-check*) |
| 3 | minor | The post-check only ever runs after port step 3 | accepted — the web no-healthcheck case uses `ET_PORT` (step 1), and *now unhealthy* takes step 2 (reuse) |
| 4 | minor | "First failure reported" is not pinned | accepted — *still starting* also requires no `css is not healthy` |
| 5 | minor | The failing-`ps` branch is untested | accepted — `ac3_ps_fails` with a `docker` wrapper on `PATH` that fails `compose … ps`. Red 3 of 3 today |
| 6 | minor | "The stack is left running" is unchecked | accepted — the css no-healthcheck case requires `db`, `web` and `css` running after the failed `up` |
| q1 | open q | Does Compose v5.0.2 return 0 for `up --wait=false` on a running stack with an `unhealthy` service? | answered by the red run: yes, exit 0, stack untouched |
| q2 | open q | Only the message prefix is matched, not the `(bin/et logs <service>)` hint | kept — the prefix is what AC-3 pins; the hint's wording may change without breaking behaviour |

### Revision 3 — round 2 (re-run 1 of 2)
**Verdict:** concerns (1 major, 3 minor, 2 open questions). Recomputed: < 2 major and no
critical, so not `blocking` and no further re-run.

| # | Severity | Finding | Resolution |
|---|---|---|---|
| 1 | major | Both post-check cases override only `css`. A T8b that checks only `css` passes, though compose's exit 0 on timeout applies to `web` too | accepted — mirror case `ac3_web_no_healthcheck`: `web` with `healthcheck: disable: true` and the real `css` watcher. `up` must exit 1 with `web is not healthy` and no `App:` line |
| 2 | minor | "Unset before `pick_port`" is never checked: the case runs `up` only from a stopped stack | accepted — a second `COMPOSE_PROJECT_NAME=et-smoke-other bin/et up` while the stack runs must exit 0 and print the first `up`'s port (reuse step under the right project) |
| 3 | minor | AC-1 drop guard: the test-DB half could pass if the drop left `event_tickets_test` | accepted — matching precondition: `RAILS_ENV=test bin/et rails runner` fails after `db:drop` |
| 4 | minor | `ac3_no_healthcheck` checks `rc 1` and `css is not healthy`, which approved revision 3 does not define | accepted — spec revision 4 must define the message `<service> is not healthy`, exit 1, both no-healthcheck cases in AC-3 and in T9's list. After it is approved, `/et-tests` re-checks these strings against the spec text (handoff) |
| q1 | open q | Some compose loaders reject `healthcheck.test` merged with `disable: true` | noted — Compose v5.0.2 accepts the merge (red runs 2026-11-30). If a later compose rejects it, its config error replaces `… is not healthy` and the check goes red. Stage 4: read that as a harness/compose issue, not a T8b bug |
| q2 | open q | Add the `css is not healthy` message check to `ac3_unhealthy` for symmetry? | rejected — when compose exits non-zero at the timeout (4 of 5 runs), `bin/et` exits through `set -e` before the post-check, so that message is not printed. `rc_nonzero` plus the 115–150 s window prove the behaviour on both paths |
| a | assumption | The stderr allow-list must also hold once T8b adds `docker compose ps` to `up` | noted — `no_probe_noise` stays strict. A `ps` warning on a successful `up` turns it red, and stage 4 deals with it then (Notes for stage 4) |

### Revision 3 — round 1
**Verdict:** blocking (2 major, 3 minor, 2 open questions) → fixed, re-run

| # | Severity | Finding | Resolution |
|---|---|---|---|
| 1 | major | The project name case runs only `up` and `down`. An `unset` placed only in those branches would pass, while `setup` / `rails` / `check` (`docker compose run`) still hit the other project | accepted — while the stack runs, `COMPOSE_PROJECT_NAME=et-smoke-other bin/et rails runner` must answer `development event_tickets_development 17.x` with no `et-smoke-other` container left. Red today: `Database not found`, containers left (2 more red checks) |
| 2 | major | The unhealthy case counts as red, but no task can turn it green (compose exits 0 on timeout 1 in 5), and the proposed fix has no reliable red proof | accepted — put to the user, who chose option A (2026-11-30): a health post-check in `bin/et up`, T8b in spec revision 4. New deterministic check `ac3_no_healthcheck` (`healthcheck: disable: true` → compose returns 0 at once): red 3 of 3 on today's `bin/et` |
| 3 | minor | Notes for stage 4 say 20–150 s; the script checks 115–150 s | accepted — note fixed, with the reason (`start_period: 300s`) |
| 4 | minor | The first red run's line reads as if `bin/et` passed | accepted — reworded: "the 2 failures were …" |
| 5 | minor | AC-1's `RAILS_ENV=test setup` guard was never seen failing | accepted — scratch-clone self-check: a plain `db:prepare` makes the dev runner fail. See *Harness self-check* |
| q1 | open q | T9 tests the committed HEAD, so an uncommitted T8a/T8b is not tested | accepted — stage 4 commits T8a/T8b before T9. Note added below |
| q2 | open q | Is compose's exit 0 on timeout a known v5.0.2 bug? | not looked up: the post-check works either way. The five observations and the versions are recorded. An upstream link can go into the T8b lesson paragraph if one exists |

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
