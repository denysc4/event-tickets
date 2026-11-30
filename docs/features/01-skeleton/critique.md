# Critique — 01-skeleton

**Status:** approved (revision 4; rounds 6–7 approved 2026-11-30 at the fourth gate.
Revision 3 was approved on 2026-11-29: rounds 1–2 at the first gate, 3–4 at the second, 5 at
the third)

## Round 1
**plan-skeptic:** concerns · **plan-executor:** blocking (labelled `concerns`, but 5 majors ≥ 2 →
`blocking` per pipeline.md) → re-run

| # | Critic | Severity | Finding | Resolution |
|---|---|---|---|---|
| 1 | skeptic | major | AC-3's `tailwind.css` check passes on a stale file in the working copy, or races the watcher on a fresh clone; nothing tests a real fresh clone | accepted — "fresh state" now includes a fresh `git clone`; `css` got a healthcheck so `up --wait` covers the first build; `setup` does not build CSS; new T9 runs AC-1/AC-3 from a fresh state |
| 2 | skeptic | minor | Compose snippets break if copied literally (string `command` with `&&`, `build: Dockerfile.dev`, no healthcheck timings) | accepted — exec-form commands, `build: { context, dockerfile }`, timings, shared `x-app` anchor |
| 3 | skeptic | minor | Nothing checks `config/master.key` stays out of the public repo | accepted — pre-push `git ls-files` / `git check-ignore` check in Approach and T6 |
| 4 | skeptic | minor | `brakeman --ensure-latest` and `bundler-audit --update` can turn `check` red with no code change | accepted — kept, documented as accepted non-determinism (security gate; fix = gem bump / Dependabot) |
| 5 | skeptic | minor | AC-2: usage vs `Docker is not running` order unclear; stderr not stated | accepted — usage/unknown first without Docker, then the Docker check, stderr |
| 6 | skeptic | minor | AC-1/AC-3 have no error case | accepted — AC-3 error cases: port taken, unhealthy service within 120 s |
| 7 | skeptic | minor | Creating `bin/et` / editing `CLAUDE.md` needs a lesson (pipeline-change rule) | accepted — lesson task added (moved into T3 in round 2) |
| 8 | skeptic | minor | TTY detection only checks stdin (`check \| tee` gets CRs) | accepted — `-T` unless both stdin and stdout are TTYs |
| 9 | skeptic | open q | `cancel-in-progress` on `main` can leave the badge "cancelled" | accepted — cancel only for `pull_request` |
| 10 | skeptic | open q | `bundle` volume hides new gems until reinstall | accepted — `setup` runs `bundle check \|\| bundle install`; CLAUDE.md says re-run `setup` after `Gemfile` changes; volume reset for a Ruby minor bump → backlog candidate |
| 11 | skeptic | open q | Literal `rails -v 8.1.4.1` vs "latest at build time" | accepted — see #16 |
| 12 | executor | major | `setup` = `bin/setup --skip-server` is underspecified | accepted — explicit chain `bundle check \|\| bundle install` → `db:prepare` → test `db:prepare`; `bin/setup` stays generated, unused |
| 13 | executor | major | `bin/et bundle` vs named volume vs image unclear | accepted — `bundle` runs in `web`, writes the volume and the bind-mounted lockfile; `build` only for Dockerfile/Ruby/OS changes |
| 14 | executor | major | Coverage threshold failing `check` is never verified | accepted — AC-5 third case (uncovered method → non-zero + SimpleCov message) |
| 15 | executor | major | bake-action → compose `run` reuse unspecified | accepted — concrete `bake-action@v6` inputs; a miss = visible rebuild, not red |
| 16 | executor | major | Hard-coded Rails 8.1.4.1; gem compatibility with Ruby 4.0 unverified | accepted — `-v '~> 8.1.0'`, record installed versions after T1; fallback = stop and ask, no silent Ruby 3.4 |
| 17 | executor | minor | `css` has no healthcheck, `--wait` doesn't cover it | accepted — same fix as #1 |
| 18 | executor | minor | AC-2 order ambiguous | accepted — same fix as #5 |
| 19 | executor | minor | Forwarded `RAILS_ENV` precedence unstated | accepted — `rspec`/`check` always set `RAILS_ENV=test` |
| 20 | executor | minor | Extra subcommands / Codecov OIDC are moving parts | partly — subcommands kept (each justified in the spec; the executor agreed they are cheap); OIDC kept with a `CODECOV_TOKEN` fallback |
| 21 | executor | minor | Badge URLs only meaningful after the repo exists | accepted — AC-7 checked after T6; badge status after merge explicitly out of the AC |
| 22 | executor | ambiguity | `rails new .` may prompt "Overwrite?" in a non-TTY run | accepted — `--skip` added |
| 23 | executor | ambiguity | "≥2 smoke examples" / which file the failing example goes in | accepted — named examples and files |

## Round 2
**plan-skeptic:** concerns (1 major) · **plan-executor:** concerns (1 major) → no re-run

| # | Critic | Severity | Finding | Resolution |
|---|---|---|---|---|
| 1 | skeptic | major | `down --rmi local` keeps the tagged `event-tickets-dev` image, so AC-1 never proves a clean build | accepted — fresh state uses `--rmi all`; AC-1 requires `docker image inspect` to fail before `setup` |
| 2 | skeptic | minor | Port `3000:3000` exposes dev error pages to the local network | accepted — `127.0.0.1:3000:3000`; port-taken case uses `nc -l 127.0.0.1 3000` |
| 3 | skeptic | minor | `coverage.json` has `/rails/...` paths; Codecov may not map them, and `fail_ci_if_error: false` hides it | accepted — `codecov.yml` `fixes: ["/rails/::"]`; AC-6 checks the report lists `app/` files |
| 4 | skeptic | minor | Ruby pinned in two places, nothing checks they match | accepted — smoke example `RUBY_VERSION == .ruby-version`; Dockerfile uses `ARG RUBY_VERSION` |
| 5 | skeptic | minor | "`logs` follows" and "unhealthy within 120 s" have no way to check them | accepted — `logs` moved to Approach; unhealthy case = `css` command `sleep infinity` |
| 6 | skeptic | minor | Lesson is committed with `CLAUDE.md` (T8), not with `bin/et` (T3) | accepted — T3 commits `bin/et`, the Commands section and the lesson together |
| 7 | skeptic | minor | AC-8 misses project.md's stale Local run line; ADR 0001 still `proposed` | accepted — AC-8 covers both lines; T8 sets ADR 0001 `accepted` |
| 8 | skeptic | open q | Bundler 4 may not install into `/usr/local/bundle` | accepted — T2 checks `gem env home` / `bundle config path`, sets `BUNDLE_PATH` if needed |
| 9 | skeptic | open q | `tailwindcss-ruby` platform gems may not resolve for the generic linux platforms | accepted — T1 checks the lockfile, adds `-gnu` platforms if needed |
| 10 | skeptic | open q | Should the red-proof commit stay in the PR history? | accepted — throwaway draft PR on `chore/ci-red-proof`, closed after it goes red (see Open questions) |
| 11 | executor | major | Codecov success is not verified, and the fallback is only a sentence | accepted — T6a (check the Codecov page) and T6b (`CODECOV_TOKEN` fallback) as sub-tasks |
| 12 | executor | minor | `ruby:4.0-slim` floats; "pinned" is inaccurate | accepted — same fix as #4 |
| 13 | executor | minor | `db` needs `POSTGRES_PASSWORD` | accepted — spelled out |
| 14 | executor | minor | AC-5 cases not reproducible as written | accepted — concrete offense (`Style/StringLiterals`) and a 15-line uncovered method |
| 15 | executor | minor | No way to simulate "Docker unreachable" | accepted — `DOCKER_HOST=unix:///nonexistent` |
| 16 | executor | minor | Port-taken check with `nc -l 3000` may be flaky on macOS | accepted — same fix as #2 |
| 17 | executor | minor | Task → AC mapping loose; no task order | accepted — explicit order, T3 no longer claims AC-5, T5 runs the AC-5 cases; fresh-clone AC-4/AC-5 rejected — CI runs `check` on a fresh runner |
| 18 | executor | minor | `setup`/`check` leave `db` running | accepted — noted as expected in Approach |
| 19 | executor | ambiguity | AC-8 "exactly the subcommands": names or descriptions? | accepted — names |
| 20 | executor | ambiguity | Who prints the `==>` headers? | accepted — `echo` inside the `bash -c` chain, written out |
| 21 | executor | ambiguity | Does a forwarded `CI=true` turn on the gate for focused runs? | accepted — yes, intended; ACs run with `CI` unset |
| 22 | executor + skeptic | open q | Is the GitHub login really `denysc4`? | resolved — `gh api user` → `denysc4`; `denysc4/event-tickets` does not exist yet |

## Round 3 — revision 2
**plan-skeptic:** concerns (1 major) · **plan-executor:** blocking (labelled `concerns`, but 2
majors ≥ 2 → `blocking` per pipeline.md) → re-run

| # | Critic | Severity | Finding | Resolution |
|---|---|---|---|---|
| 1 | skeptic | major | `pg_isready` without `-h` probes the socket; on a fresh volume the init server is socket-only, so `db` can turn healthy before TCP works and `setup` fails at random (every CI run) | accepted — healthcheck `pg_isready -U postgres -h 127.0.0.1`, reason in Approach; T3a fixes the compose file (T2 fix-up) |
| 2 | skeptic | minor | AC-3 unhealthy case passes falsely: `tailwind.css` from the happy path stays on the bind mount; "no container started" cases need a `down` first | accepted — both preconditions in AC-3 |
| 3 | skeptic | minor | Printed `http://localhost:<P>` can reach another program on `::1`, which the `127.0.0.1` probe does not see | accepted — `up` prints `http://127.0.0.1:<P>`; AC-3, AC-7 and the Approach updated |
| 4 | skeptic | minor | `docker compose port` output is trusted unchecked; empty `ET_PORT` undefined | accepted — parsed port validated, else falls through to the probe; empty `ET_PORT` = unset |
| 5 | skeptic | minor | `spec_helper.rb` comment and `skeleton.sh` still describe the dropped `/rails/` + `codecov.yml` design and fixed port 3000 | accepted — T4 names the comment fix; `/et-tests` must rewrite the AC-3/AC-4/AC-6/AC-7 checks (see handoff) |
| 6 | skeptic | open q | `--rmi all` also removes `postgres:17`, which another project may use, so the fresh-state `down` can fail | accepted — fresh state = `down -v` + `docker rmi event-tickets-dev` |
| 7 | skeptic | open q | Codecov upload without `disable_search` may pick up `.resultset.json` | accepted — `disable_search: true` |
| 8 | skeptic | open q | Bind error text on Docker Desktop not verified | accepted — AC-3 allows both strings; T9 confirms |
| 9 | skeptic | open q | Fixed project name shares containers/volumes across checkouts and worktrees | → open question for the user |
| 10 | executor | major | AC-5 coverage case not guaranteed to cross 90% | accepted — measured during critique: `CI=true bin/et rspec` → 10 / 10 lines; the case makes it 11 / 26 (~42%); numbers in AC-5 |
| 11 | executor | major | AC-3 is a large manual matrix; T9's fresh state wipes the dev env mid-feature | accepted — AC-3 says the cases run from `spec/smoke/skeleton.sh`; T9 is last, after T6–T8, and says why |
| 12 | executor | minor | Codecov badge may not serve an SVG before the first upload | accepted — AC-7 checked after T6a |
| 13 | executor | minor | AC-8 "exactly the subcommand names" ambiguous | accepted — every `help` name appears as a backticked `bin/et <name>`, no extra name |
| 14 | executor | minor | Port logic exceeds the roadmap step | rejected — the user's revision-2 decision (raised again in round 4, see Open questions) |
| 15 | executor | minor | Reuse of a restarting/unhealthy `web`'s port unstated | accepted — stated as intended |
| 16 | executor | minor | Generated `ci.yml` jobs (`scan_ruby`, …) could stay next to the new job | accepted — `ci.yml` rewritten whole, generated jobs named and removed |
| 17 | executor | ambiguity | Codecov "page" = UI or API; "at most 120 s" timing | accepted — "web UI"; "within ~130 s" |
| 18 | executor | ambiguity | T4/T5 unticked though implemented | accepted (round 4) — each says what is left |

## Round 4 — revision 2, re-run
**plan-skeptic:** LGTM (5 minors) · **plan-executor:** concerns (1 major) → not blocking, no
further re-run

| # | Critic | Severity | Finding | Resolution |
|---|---|---|---|---|
| 1 | executor | major | Port selection is the largest piece of the feature and not in the roadmap; simpler: `127.0.0.1::3000` + print `docker compose port` | not changed — the user's revision-2 decision; put to the user as an open question |
| 2 | executor | minor | Tasks and commit history disagree (T4/T5 done in `efbfb89`) | accepted — T4/T5 say what is left |
| 3 | executor | minor | AC-5 coverage snippet may fail rubocop first and never reach the coverage gate | accepted — exact snippet (`def smoke_uncovered`, 15 × `puts "line N"`) and the `==> rspec` header required |
| 4 | executor | minor | Several assertions lack a check command | partly — `web` publish check = `docker ps --format '{{.Ports}}'`; the JSON-key and other commands are `/et-tests`' job in `skeleton.sh`; Codecov UI check stays manual (once) |
| 5 | executor | minor | How the `css` command is "temporarily replaced" is unsaid; a failed script could leave the tracked compose file edited | accepted — override file in the scratchpad via `COMPOSE_FILE`, tracked file never edited; `bin/et` passes compose env vars through |
| 6 | executor | minor | Root-owned files on the bind mount | accepted as stated risk — Approach "File ownership" line |
| 7 | executor | minor | Fresh-state procedure is destructive, clone shares names | rejected — already covered (T9 last and why; AC header states the shared project name) |
| 8 | executor | minor | `nc -lk` flags depend on the netcat flavour | accepted — AC-3 names macOS BSD `nc` (the dev host) |
| 9 | executor | ambiguity | `<P>` computed by the same probe as `bin/et` would mirror its bugs | accepted — the smoke script uses `nc -z` |
| 10 | executor | ambiguity | "Never touch Docker" untestable | accepted — failing `docker` stub first on `PATH` |
| 11 | executor | ambiguity | AC-8 "no other `bin/et <name>`" vs `bin/et rails runner` | accepted — `<name>` = first word after `bin/et` |
| 12 | executor | ambiguity | AC-6 "green" with `fail_ci_if_error: false` | accepted — green = job only; AC-6 needs T6a too |
| 13 | executor | open q | Is the ~130 s unhealthy case worth it? `css` without `depends_on: db`? | rejected — runs once in T9 and is the only proof `--wait` fails; the watcher does not query the DB |
| 14 | skeptic | minor | `bin/et help` and the `CLAUDE.md` row still say `http://localhost:3000` | accepted — AC-8 and T3a: no fixed app URL in either |
| 15 | skeptic | minor | `ET_PORT` check: `08` (octal) and 20-digit overflow; boundaries untested | accepted — `^[1-9][0-9]{0,4}$` then `10#` range check, same for the parsed port; AC-3 adds `0`, `65536`, `08`, empty |
| 16 | skeptic | minor | `actions/checkout@v4` older than the generated `@v6` (Node 20 retiring) | accepted — `@v6`; other action majors = current at T6, recorded in the Approach |
| 17 | skeptic | minor | No `timeout-minutes` on the CI job | accepted — `timeout-minutes: 20` |
| 18 | skeptic | minor | Probe prints `Connection refused` noise; `docker compose port` under `set -e` ends the script | accepted — `2>/dev/null` on the probe, `docker compose port` inside an `if`; AC-3: `up` prints nothing on stderr |
| 19 | skeptic | open q | Shared project name across checkouts | → open question for the user (same as round 3 #9) |
| 20 | skeptic | open q | "`<P>` held → higher port" contradicts the all-held case when `<P>` = 3009 | accepted — that case is skipped when `<P>` = 3009 |

## Round 5 — revision 3
**plan-skeptic:** LGTM (2 minors) · **plan-executor:** LGTM (5 minors) → not blocking, no re-run

| # | Critic | Severity | Finding | Resolution |
|---|---|---|---|---|
| 1 | skeptic | minor | Approach's `setup` chain says `bin/rails db:prepare`; with a forwarded `RAILS_ENV=test` the development DB is never prepared (`bin/et` itself already uses `RAILS_ENV=development`) | accepted — Approach says `RAILS_ENV=development bin/rails db:prepare` and why; matches `bin/et:98`, no code change |
| 2 | skeptic + executor | minor | AC-3's stderr allow-list (`Container`/`Network`/`Volume`/`Image`) is unverified against compose's non-TTY output; `[+] Running`, `WARN` or build lines would fail it falsely | accepted — AC-3: `up` runs after `setup` (no build output); T9 confirms the list, another compose line extends the AC and `skeleton.sh` together. Executor's alternative (a deny-list of known `bin/et` strings) rejected — it would miss unknown noise such as a bash error |
| 3 | executor | minor | Status says `draft` although earlier revisions were approved; T4/T5 notes say work is left though both are ticked | partly — `draft` was correct until this round (now `critiqued`); T4/T5 notes and the task-order sentence cleaned up (finished in `3125b75`) |
| 4 | executor | minor | AC-3 port cases rely on BSD `nc` flags and would break on Linux | accepted — AC-3 says `skeleton.sh` targets the macOS dev host; CI does not run it |
| 5 | executor | minor | AC-5 edits tracked files; an interrupted run could leave a dirty tree | accepted as wording — already implemented (`skeleton.sh` backs up and restores from an `EXIT` trap); AC-5 now says so |
| 6 | executor | minor | Port selection is large for a skeleton | not changed — the user's second-gate decision; the executor records it only as a known cost |
| 7 | executor | ambiguity | AC-6 Codecov UI check leaves no recorded evidence | rejected — T6a is done; the PR description is `/et-review`'s job, where the evidence can be linked |
| 8 | executor | ambiguity | AC-7 badge URLs hard-code `denysc4/event-tickets` | rejected — the repo exists under that name (T6 done) |
| 9 | skeptic | open q | An exported `COMPOSE_PROJECT_NAME` overrides `name: event-tickets`; the smoke script's raw `docker compose down -v` would then delete another project's volumes | accepted for the smoke script — "fresh state" requires `COMPOSE_PROJECT_NAME` unset (`skeleton.sh` must add it to its `unset` line). For `bin/et` itself → open question for the user |
| 10 | skeptic | open q | Does a wording-only revision need re-approval? | answered — yes, this gate re-approves revision 3 (pipeline: a changed spec goes through critique) |

## Round 6 — revision 4
**plan-skeptic:** concerns · **plan-executor:** blocking (labelled `concerns`, but 3 majors ≥ 2
→ `blocking` per pipeline.md) → re-run

Revision 4 was applied in this stage from the user's decision A (`/et-tests` revision 3,
2026-11-30): `/et-critique` ran without an `/et-spec` step, and the skill applies changes the
user asked for before a new round.

| # | Critic | Severity | Finding | Resolution |
|---|---|---|---|---|
| 1 | skeptic | major | Both no-healthcheck cases test only the empty-`Health` branch. The `starting` state of the real exit-0 timeout is caught only by the 1-in-5 path, so a "fail only when empty" check passes | accepted — new *still starting* case: `bin/et up --wait=false` (last flag wins, checked on v5.0.2: exit 0 after ~2 s, `web`/`css` `starting`) → exit 1, `web is not healthy`, no `App:`. The "deterministic form" sentence now says what the cases cover |
| 2 | executor | major | `{{.Health}}` is unverified across versions; an empty value counts as unhealthy | accepted — checked on Compose v5.0.2: `healthy` for a healthy service (the `Health` key of `ps --format json`), empty with exit 0 for a stopped one, exit 1 for an unknown service. Recorded in Approach. The happy path is the first test of the template |
| 3 | executor | major | The `web` no-healthcheck case vs port reuse: it is unclear which message wins, and whether the check runs on a reused port | accepted — `web` is checked first and the first failure is reported. The check runs whatever the port's source. Each case starts with `down` |
| 4 | executor | major | The unhealthy case's two exit paths give different stderr, and the AC pins neither | accepted — the case asserts a non-zero exit and no `App:` line; its message is explicitly not pinned |
| 5 | executor | minor | T8a/T8b land after the PR is open; nothing says a CI re-run follows | accepted — `bin/et check` and a push after T8a/T8b; CI does not run `up` |
| 6 | executor | minor | The roadmap says `tests` while the spec is in revision | accepted — this stage sets the row to `critique` |
| 7 | executor | minor | The "in any state" check names no command | accepted — `docker ps -aq --filter label=com.docker.compose.project=et-smoke-other` is empty |
| 8 | executor | minor | AC-3 is large; move the 130 s unhealthy case to its own target | rejected — it is the only case that runs the real `--wait-timeout` path, and AC-3 runs only in T9 (once, destructive) |
| q1 | skeptic | open q | A partial `bin/et up db` would now always fail | decided (recommendation, see Open questions for the user) — `up` takes compose flags only (`up [flags]` in `bin/et help`); service names are unsupported |
| q2 | skeptic | open q | A failing `ps` call is undefined; its stderr could break the AC-3 stderr rule | accepted — a failing `ps` counts as not healthy, and its stderr goes to `/dev/null` |
| q3 | skeptic | open q | The `{{.Health}}` strings are assumed | accepted — see #2 |
| q4 | skeptic | open q | After a failed post-check, the stack keeps running | accepted — stated: left running for `bin/et logs`, and `bin/et down` stops it |
| q5 | executor | open q | `{{.Health}}` on older compose / the CI runner's version | answered — CI runs `bin/et check`, not `up`; the dev host's compose is the one that matters |

## Round 7 — revision 4, re-run 1 of 2
**plan-skeptic:** concerns · **plan-executor:** concerns (1 major each; labels match) → no
re-run

| # | Critic | Severity | Finding | Resolution |
|---|---|---|---|---|
| 1 | skeptic | major | One-off `bin/et rails/console/check` containers inherit `web`'s healthcheck and stay `starting`. If `ps` lists them, `up` fails a healthy stack | accepted after a check on Compose v5.0.2: plain `ps web` lists only `event-tickets-web-1`, and `ps -a` adds `event-tickets-web-run-…` (`starting`). Approach pins plain `ps`, never `-a`. New AC-3 *one-off running* case: `up` while `docker compose run --rm -T web sleep 120` runs → exit 0 and `App:` |
| 2 | executor | major | The post-check dies silently under `set -e` if `ps` fails, unless written with `\|\|` | accepted — Approach: `h=$(… 2>/dev/null) \|\| h=""`, as step 2 does for `docker compose port` |
| 3 | both | minor | *Still starting* can flake: Rails may pass `/up` before `ps` runs | accepted — the override also gives `web` `sleep infinity` and `start_period: 300s`, so both stay `starting` every time |
| 4 | executor | minor | Flags that start or wait for nothing (`--wait=false`, `--no-start`, `--dry-run`, `--help`) fail the post-check | accepted — stated as unsupported, no code for them. `--wait=false` is only the test's way in |
| 5 | executor | minor | T8a placement is vague; `.env` is not covered | accepted — right after `bin/et`'s `cd` to the repo root. `.env` is out of scope (none exists, `/.env*` is gitignored) |
| 6 | executor | minor | T9's single run: how failures are re-run | accepted — one `spec/smoke/skeleton.sh AC-1 AC-3` run. A failure → fix, commit, re-run that command, after T6–T8b are committed |
| 7 | executor | minor | Open questions read "_none_" followed by 5 decisions | accepted — new `## Decisions` section; Open questions is `_none_` |
| 8 | skeptic | minor | No case catches a skipped `\|\|` on `ps` | partly — the Approach sentence (#2) is the fix. A static grep guard was rejected: the exact shell form is the coder's choice, and a grep on it would pin the wording, not the behaviour |
| q1 | skeptic | open q | Does T9 need to catch the exit-0 timeout? | answered in AC-3 — the four post-check cases stand in for it, and a T9 run where compose exits non-zero at the timeout is enough |
| q2 | executor | open q | Brakeman / advisory DB updates can turn CI red | already accepted at the first gate (security-gate non-determinism) |

## Conflicts for the user
- _none_ — the critics did not contradict each other.

## Open questions for the user

Revision 4 (this gate):
- **What `bin/et up` accepts** (skeptic round 6 q1, executor round 7 #4). With the post-check,
  `up` fails unless both `web` and `css` end up healthy. So `bin/et up db` and flags that skip
  starting or waiting (`--no-start`, `--wait=false`, `--dry-run`) now always fail.
  Recommendation, already written into the spec: `up` starts the whole stack and always waits;
  its args are compose flags (`up [flags]` in `bin/et help`); the rest is unsupported, with no
  code for it. Alternative: check only the services this `up` started, which means parsing
  compose args in bash for a use nobody has asked for. **Decided below: recommendation.**

Revision 3 (third gate, decided below):
- **`COMPOSE_PROJECT_NAME` in `bin/et`** (skeptic, round 5): `bin/et` passes compose env vars
  through, so a value exported for another project makes `bin/et down` / `setup` / `rspec` act
  on that project's containers and DBs. Recommendation: `bin/et` unsets `COMPOSE_PROJECT_NAME`
  (one line, plus a `skeleton.sh` check; the file's `name:` stays the single source until the
  backlog's per-checkout name replaces it). Alternative: leave it to "one checkout per machine"
  for step 1. **Decided below: unset.**

Revision 2 (second gate, decided below):
- **Port selection scope** (executor, round 4 major): keep the revision-2 design (probe
  3000–3009, reuse a running `web`'s port, `ET_PORT` override) or switch to `127.0.0.1::3000`
  (Docker picks an ephemeral port) + print `docker compose port web 3000`. Recommendation: keep
  — a stable URL across restarts; AC-3 covers the logic.
- **Shared compose project name** (skeptic, rounds 3 and 4): every checkout or worktree shares
  `event-tickets` containers and volumes. Recommendation: keep for step 1, record "one checkout
  per machine" in ADR 0001's Consequences in T8, backlog a per-checkout project name.

First gate (rounds 1–2, already decided):
- **Accepted non-determinism in `check`:** `brakeman --ensure-latest` and `bundler-audit
  --update` can fail a PR with no code change (and need network). Recommendation: keep — that is
  what a security gate is for; Dependabot bumps the gems.
- **Red proof on a throwaway draft PR** (`chore/ci-red-proof`, closed after it goes red) instead
  of a commit + revert in the feature PR. Recommendation: throwaway PR — keeps the portfolio PR
  history clean.
- **Codecov via OIDC** with a `CODECOV_TOKEN` fallback that only you can add (repo secret).
  Recommendation: try OIDC first.

## Decisions — first gate (2026-11-29)
User replied `ok`: the spec is approved and all three recommendations above are taken — keep the
security-gate non-determinism, red proof on a throwaway draft PR, Codecov via OIDC first.

## Decisions — second gate (2026-11-29)
User replied `ok` (`/et-critique 01-skeleton ok`): revision 2 is approved and both
recommendations are taken.
- **Port selection:** the revision-2 design stays (probe 3000–3009, reuse a running `web`'s
  port, `ET_PORT` override). The executor's round-4 major is closed by this decision.
- **Shared compose project name:** `name: event-tickets` stays for step 1. T8 adds "one checkout
  per machine" to ADR 0001's Consequences (spec T8 updated). The per-checkout project name was
  added to `docs/backlog.md` in this commit.

## Decisions — third gate (2026-11-29)
User replied `ok`: revision 3 is approved and the recommendation is taken.
- **`COMPOSE_PROJECT_NAME`:** `bin/et` unsets it before any compose call. Spec: Approach states
  it, AC-3 gains a project name case (`COMPOSE_PROJECT_NAME=et-smoke-other` exported → only
  `event-tickets` containers run), new task T8a (code + lesson paragraph, one commit) before T9.
  `/et-tests` also adds `COMPOSE_PROJECT_NAME` to the `unset` line of `spec/smoke/skeleton.sh`.

## Decisions — fourth gate (2026-11-30)
User replied `ok`: revision 4 is approved and the recommendation is taken.
- **What `bin/et up` accepts:** `up` starts the whole stack and always waits. Its args are
  compose flags (`up [flags]` in `bin/et help`). Service names and flags that start or wait for
  nothing are unsupported, with no code for them. The spec already says so (Approach, T8b).
