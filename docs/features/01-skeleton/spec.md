# 01. Skeleton

**Goal:** a developer (or Claude) clones the repo, runs `bin/et setup` and `bin/et check`, and
gets a running Rails 8.1 app on Postgres 17 with RSpec, RuboCop, Brakeman, bundler-audit and a
CI that runs the same checks — with no Ruby on the host.
**Roadmap step:** [1 — Skeleton](../../roadmap.md)
**Status:** draft (revision requested in `/et-code`, 2026-11-29 — see Open questions)
**Mode:** light (smoke checks instead of feature tests, see [pipeline.md](../../pipeline.md#light-mode-roadmap-step-1-only))
**ADR:** [0001 — Develop and run CI inside Docker through `bin/et`](../../adr/0001-docker-everywhere-via-bin-et.md)

## Acceptance criteria

All are smoke checks run from the host shell, with `CI` unset unless stated. **"Fresh state"** =
`docker compose down -v --rmi all` in the working copy (removes containers, volumes, and the
tagged `event-tickets-dev` and `postgres:17` images — `--rmi local` would keep the tagged dev
image), then a fresh `git clone` of the branch into a temporary directory (so no gitignored
build output, `tmp/`, `log/` or `config/master.key` from the working copy). Both copies share
the compose project name `event-tickets`.

- **AC-1 Setup.** Given a fresh state and Docker running (`docker image inspect
  event-tickets-dev` fails), when `bin/et setup` runs, then it exits 0, the image
  `event-tickets-dev` now exists (built from `Dockerfile.dev` in this run), and both the
  development and test databases exist:
  `bin/et rails runner 'puts ActiveRecord::Base.connection.select_value("SHOW server_version")'`
  prints `17.x`, and the same command prefixed with `RAILS_ENV=test` succeeds. Running `bin/et setup` a second
  time also exits 0 (idempotent).
- **AC-2 `bin/et` errors.** `bin/et` with no arguments, `bin/et help`, and `bin/et <unknown>`
  print the usage (every subcommand with a one-line description) and never touch Docker; `help`
  exits 0 and prints to stdout, the other two exit 1 and print to stderr. When the Docker daemon
  is unreachable (simulated with `DOCKER_HOST=unix:///nonexistent`), every other subcommand
  (e.g. `bin/et rspec`) exits 1 with `Docker is not running` on stderr and no compose output.
- **AC-3 Up / down.** Given a fresh state after `bin/et setup`, when `bin/et up` runs, it returns
  only after both `web` and `css` are healthy, and then `curl -fsS http://localhost:3000/up`
  returns 200 and `app/assets/builds/tailwind.css` exists and is non-empty (built by the `css`
  watcher — `setup` does not build CSS, so the file can come only from the watcher). After
  `bin/et down` no `event-tickets` container is running and the `curl` fails. *Error cases:*
  with `nc -l 127.0.0.1 3000` holding the port, `bin/et up` exits non-zero; with the `css`
  command temporarily replaced by `["sleep", "infinity"]`, `bin/et up` exits non-zero after
  ~120 s (reverted afterwards).
- **AC-4 Check passes.** On the skeleton, `bin/et check` runs `rubocop` → `brakeman` →
  `bundler-audit` → full `rspec`, in that order, and exits 0. RSpec runs the three smoke examples
  (`spec/requests/health_spec.rb`: `GET /up` → 200; `spec/smoke/environment_spec.rb`: the test DB
  is Postgres 17, and `RUBY_VERSION` equals `.ruby-version`), SimpleCov enforces line coverage
  ≥ 90% and writes `coverage/coverage.json`.
- **AC-5 Check fails fast.** Each case is a temporary change, reverted after the check:
  - `def smoke_offense = 'single quotes'` in `app/helpers/application_helper.rb`
    (`Style/StringLiterals`, enforced by omakase) → `bin/et check` exits non-zero and its output
    has the `==> rubocop` header but no `==> brakeman`, `==> bundler-audit` or `==> rspec`;
  - `expect(1).to eq(2)` in `spec/requests/health_spec.rb` → exits non-zero;
  - a never-called method with 15 statement lines in `app/helpers/application_helper.rb` →
    exits non-zero and prints SimpleCov's minimum-coverage message.
  A focused run (`bin/et rspec spec/requests/health_spec.rb`) on the clean tree passes and is
  **not** failed by the coverage threshold.
- **AC-6 CI.** Workflow `CI` (`.github/workflows/ci.yml`) runs on every pull request and every
  push to `main`: builds the dev image with a layer cache, runs `bin/et setup` then
  `bin/et check`, then uploads `coverage/coverage.json` to Codecov. It is green on this
  feature's PR, and Codecov's page for the PR's head commit shows a report that lists files
  under `app/` (proves the `/rails/` path mapping). The job's result is the exit code of
  `bin/et check`: a failing check makes the job red (proved once, see T6).
- **AC-7 README.** `README.md` has the project name, a one-paragraph pitch, a CI status badge
  (`https://github.com/denysc4/event-tickets/actions/workflows/ci.yml/badge.svg`) and a Codecov
  badge (`https://codecov.io/gh/denysc4/event-tickets/graph/badge.svg`), each linking to its
  page; a Quickstart (requirement: Docker; `bin/et setup`, `bin/et up`, open
  `http://localhost:3000`); and links to `docs/`. Checked after T6 (the repo exists): both badge
  URLs return HTTP 200 with an SVG body. The badges show a real status only after the PR merges
  to `main` — that is not part of this AC. *(Error case: n/a — static content.)*
- **AC-8 Docs match reality.** The Commands section of `CLAUDE.md` lists exactly the subcommand
  names `bin/et help` prints, says to run `bin/et setup` after pulling `Gemfile` changes, and no
  longer says "Not available yet". `docs/project.md` says Ruby 4.0; its CI line says CI runs
  `bin/et check` in Docker with Codecov (no "Postgres service container"); its Local run line
  says `bin/et setup` / `bin/et up` (no `docker compose up` or `bin/setup`). ADR 0001 is
  `accepted`. *(Error case: n/a.)*

## Approach

- **Versions.** Ruby 4.0 (latest 4.0.x patch at build time), Rails 8.1 (latest 8.1.x patch at
  build time, pinned by `Gemfile.lock`), PostgreSQL 17 (`postgres:17` image). The Ruby patch is
  pinned in two places — `.ruby-version` and `ARG RUBY_VERSION=4.0.x` in `Dockerfile.dev`
  (`FROM ruby:${RUBY_VERSION}-slim`) — and the smoke spec fails `check` when they differ. The
  bootstrap command installs `'~> 8.1.0'`; installed in T1: **Ruby 4.0.10, Rails 8.1.4.1,
  Bundler 4.0.20** (`rails new` already listed `x86_64-linux(-gnu)` and `aarch64-linux-gnu` in
  `Gemfile.lock`, each with a `tailwindcss-ruby` platform gem, so no `--add-platform` was
  needed). **Fallback:** if a required gem
  (`rspec-rails`, `simplecov`, `bundler-audit`, `tailwindcss-rails`, …) does not install or boot
  on Ruby 4.0, stop and ask the user — do not silently drop to Ruby 3.4.
- **Bootstrap (one-off, the only raw `docker` command in this feature — `bin/et` does not exist
  yet):**
  `docker run --rm -v "$PWD":/rails -w /rails ruby:4.0 sh -c "gem install rails -v '~> 8.1.0' && rails new . --name=event_tickets --database=postgresql --css=tailwind --skip-test --skip-system-test --skip"`.
  `--skip` keeps every existing file (`CLAUDE.md`, `docs/`, `.claude/`) without prompting, so the
  non-TTY run cannot hang on an "Overwrite?" question; the generated `README.md` is replaced in
  T7. `rails new` does not `git init` inside an existing repo. Then
  `bundle lock --add-platform x86_64-linux aarch64-linux` (inside the container) so the lockfile
  works on Apple Silicon Docker and on the x86_64 CI runner; check that `Gemfile.lock` resolves a
  `tailwindcss-ruby` platform gem for both (add the `-gnu` platform names if Bundler needs them).
  Kamal, Thruster, Solid Queue/Cache/Cable configs and the production `Dockerfile` stay as
  generated — their use is decided in steps 4 and 7.
- **Dev containers** ([ADR 0001](../../adr/0001-docker-everywhere-via-bin-et.md)).
  `Dockerfile.dev` (new): `ARG RUBY_VERSION`, `FROM ruby:${RUBY_VERSION}-slim` +
  `build-essential libpq-dev postgresql-client libyaml-dev pkg-config git curl`, `WORKDIR /rails`
  (the healthchecks use relative paths), copies `Gemfile*` and runs `bundle install`. In T2,
  check that `gem env home` and `bundle config path` point to `/usr/local/bundle` under Ruby 4.0
  / Bundler 4 — otherwise the `bundle` volume does nothing; set `BUNDLE_PATH=/usr/local/bundle`
  explicitly if they do not. `docker-compose.yml` (new), project name `event-tickets`. `web` and
  `css` share one YAML anchor (`x-app: &app`) with
  `build: { context: ., dockerfile: Dockerfile.dev }` and `image: event-tickets-dev`, so compose
  never tries to pull that image from a registry and the second build is a cache hit:
  - `db`: `postgres:17`, env `POSTGRES_USER=postgres POSTGRES_PASSWORD=postgres`, named volume
    `pgdata`, healthcheck `pg_isready -U postgres` (`interval: 2s`, `retries: 15`); port **not**
    published to the host (no clash with a local Postgres).
  - `web`: `<<: *app`, source bind-mounted at `/rails`, named volume `bundle:/usr/local/bundle`,
    env `DB_HOST=db DB_USER=postgres DB_PASSWORD=postgres`, command
    `["sh", "-c", "rm -f tmp/pids/server.pid && exec bin/rails server -b 0.0.0.0 -p 3000"]`
    (exec form — a plain string is not run through a shell), port `127.0.0.1:3000:3000` (the dev
    server shows full error pages, so it must not be reachable from the local network),
    `depends_on: db (service_healthy)`, healthcheck `["CMD", "curl", "-fsS", "localhost:3000/up"]`
    (`interval: 2s`, `start_period: 20s`, `retries: 15`).
  - `css`: `<<: *app`, same mounts, command `["bin/rails", "tailwindcss:watch[always]"]`
    (`[always]` keeps the watcher alive without a TTY), healthcheck
    `["CMD", "test", "-s", "app/assets/builds/tailwind.css"]` (same timings) so `up --wait`
    covers the first build.
- **`config/database.yml`** reads `host`/`username`/`password` from `DB_HOST`/`DB_USER`/
  `DB_PASSWORD` (defaults `localhost`/`postgres`/`postgres`); `DATABASE_URL` is deliberately not
  used in dev/test (it would also redirect the test DB).
- **`bin/et`** (new, bash, `set -euo pipefail`). Order of work: (1) no argument, `help` or an
  unknown subcommand → print usage and exit (AC-2), without touching Docker; (2) `docker info`
  fails → `Docker is not running` on stderr, exit 1; (3) dispatch. Uses
  `docker compose run --rm` and adds `-T` unless **both** stdin and stdout are TTYs
  (`[ -t 0 ] && [ -t 1 ]`), so CI and `bin/et check | tee log` get clean output. Forwards
  `RAILS_ENV` and `CI` from the host environment when they are set; `rspec` and `check` always
  set `RAILS_ENV=test`, overriding a forwarded value (a forwarded `CI=true` does turn on the
  coverage gate for a focused `rspec` run — intended, it mirrors CI). `run` starts `db` as a
  dependency and leaves it running after `setup`/`check`/`rspec`; that is expected, `bin/et
  down` stops it. Subcommands:
  - `help`; `build` (`docker compose build` — needed only after a `Dockerfile.dev` change or a
    Ruby/OS-package bump);
  - `setup` — in `web`: `bundle check || bundle install` → `bin/rails db:prepare` →
    `RAILS_ENV=test bin/rails db:prepare`. Explicit chain instead of the generated `bin/setup`
    (which also starts a server and clears logs); `bin/setup` stays as generated but `bin/et`
    does not call it. Re-run after pulling `Gemfile` changes;
  - `up` (`docker compose up -d --wait --wait-timeout 120`), `down`, `logs`
    (`docker compose logs -f`, follows the logs of the detached services);
  - `rails …`, `rspec …`, `rubocop …`, `brakeman`, `console`, `bash`;
  - `bundle …` — runs `bundle` in `web`: gems install into the `bundle` volume and
    `Gemfile`/`Gemfile.lock` change on the bind mount, so no rebuild is needed;
  - `check` (below).

  Beyond the list planned in `CLAUDE.md` it adds `build` (CI cache + Dockerfile changes),
  `bundle` (adding gems without host Ruby), `logs` (`up` is detached) and `help` (AC-2);
  approving this spec approves that list. `bin/et` and `CLAUDE.md` are pipeline files, so T3
  commits `bin/et`, the `CLAUDE.md` Commands section and a lesson together.
- **`bin/et check`** runs one `bash -c` chain inside one container with `CI=true RAILS_ENV=test`:
  `echo "==> rubocop" && bin/rubocop && echo "==> brakeman" && bin/brakeman --no-pager && echo
  "==> bundler-audit" && bin/bundler-audit check --update && echo "==> rspec" && bundle exec
  rspec` — the headers let AC-5 see what ran. Rails 8.1's `bin/ci` / `config/ci.rb` are deleted:
  `bin/et check` is the single entry point and must stop at the first failure. If `rails new`
  did not generate `bin/bundler-audit`, add the `bundler-audit` gem (group
  `:development, :test`) and its binstub. **Accepted non-determinism:** the generated
  `bin/brakeman` passes `--ensure-latest` and bundler-audit `--update` fetches the advisory DB,
  so `check` can turn red without a code change (a new Brakeman release or advisory) and needs
  network. That is the point of a security gate; the fix is a gem bump (`bin/et bundle update
  <gem>` or the Dependabot PR — `.github/dependabot.yml` stays).
- **RSpec**: `rspec-rails` (~> 8.0) and `simplecov` (`require: false`) in group
  `:development, :test`; `rails generate rspec:install`. Smoke specs (new):
  `spec/requests/health_spec.rb` (`GET /up` → 200) and `spec/smoke/environment_spec.rb`
  (`SHOW server_version` starts with `17.`; `RUBY_VERSION == File.read(".ruby-version").strip`
  after stripping a `ruby-` prefix). FactoryBot and Capybara come with the first model and UI
  (step 2).
- **SimpleCov** starts at the top of `spec/spec_helper.rb` with the `rails` profile, HTML +
  JSON formatters (`SimpleCov::Formatter::JSONFormatter`, writes `coverage/coverage.json` for
  Codecov) and `minimum_coverage 90` **only when `ENV["CI"]` is set** — so focused local runs are
  not failed by coverage (AC-5). Below the threshold SimpleCov exits non-zero from `at_exit`,
  which fails the `&&` chain (proved by AC-5). With `CI` set, `config/environments/test.rb`
  (generated: `config.eager_load = ENV["CI"].present?`) eager-loads `app/`, so the coverage of
  unloaded files is counted the same way locally (`bin/et check`) and in CI.
- **CI** (`.github/workflows/ci.yml` replaces the generated one; generated `.github/dependabot.yml`
  stays). One job on `ubuntu-latest`, triggers `pull_request` and `push: branches: [main]`,
  `concurrency: { group: ci-${{ github.ref }}, cancel-in-progress: ${{ github.event_name ==
  'pull_request' }} }` (superseded PR runs are cancelled; `main` runs never are, so the badge
  never shows "cancelled"). `permissions: { id-token: write, contents: read }`. Steps:
  1. `actions/checkout@v4`;
  2. `docker/setup-buildx-action@v3`;
  3. `docker/bake-action@v6` with `source: .`, `files: docker-compose.yml`, `targets: web`,
     `load: true`, `set: |` `*.cache-from=type=gha` / `*.cache-to=type=gha,mode=max` — the
     compose `image:` tags the result `event-tickets-dev`;
  4. `bin/et setup` — `docker compose run` finds `event-tickets-dev` and does not rebuild; a
     mismatch only costs a rebuild (slow, not red), visible as a `Building web` line in the log;
  5. `bin/et check`;
  6. `codecov/codecov-action@v5` with `use_oidc: true`, `files: coverage/coverage.json`,
     `fail_ci_if_error: false`.

  `codecov.yml` (new) has `fixes: ["/rails/::"]`: SimpleCov writes absolute container paths
  (`/rails/app/…`), which must map to repo paths. The 90% gate is SimpleCov's, so a Codecov
  outage or format change does not turn CI red — which is why AC-6 checks the Codecov page by
  hand once.
- **GitHub repo**: Claude creates `denysc4/event-tickets` (public, empty; `gh` is logged in as
  `denysc4`, the name is free — checked during critique) with `gh repo create`, adds `origin`.
  Before the first push: `git ls-files config/master.key` is empty and
  `git check-ignore config/master.key` succeeds. `main` is pushed **by the user**
  (`! git push -u origin main`), because Claude never pushes to `main`; then Claude pushes
  `feat/01-skeleton` and opens the PR.
- **Red proof** (AC-6): on a throwaway branch `chore/ci-red-proof` cut from `feat/01-skeleton`,
  one commit with `expect(1).to eq(2)`, pushed as a draft PR; once its CI is red, the PR is
  closed and the branch deleted. The feature PR's history stays clean.
- **Invariants:** untouched — no seats, check-ins, money, QR tokens or jobs in this step.
  Postgres 17 (CHECK constraints, row locks, unique indexes) is what steps 4–6 rely on.
- **Pundit / new tables:** none. The only endpoint is Rails' built-in `GET /up`
  (`Rails::HealthController`), public by design.

## Tasks

Order: T1 → T2 → T3 → T4 → T5 → T6 → T7 → T8 → T9 (each needs the previous ones).

- [x] T1 Bootstrap the Rails 8.1 app on Ruby 4.0 in a one-off container (command above, with
  `--skip`); add linux platforms to `Gemfile.lock` and check `tailwindcss-ruby` resolves for
  both; delete `bin/ci` and `config/ci.rb` if generated; record the installed Ruby/Rails versions
  in the Approach — AC-1, AC-4
- [x] T2 `Dockerfile.dev` (`ARG RUBY_VERSION`, check the gem path is `/usr/local/bundle`),
  `docker-compose.yml` (`x-app` anchor; `db` with `POSTGRES_PASSWORD`, `web` on
  `127.0.0.1:3000`, `css`, all with healthchecks; volumes `pgdata`, `bundle`);
  `config/database.yml` reads `DB_HOST`/`DB_USER`/`DB_PASSWORD` — AC-1, AC-3
- [x] T3 `bin/et` with all subcommands from the Approach (except `check`'s body, T5), usage
  before the Docker check, TTY detection on stdin and stdout, `RAILS_ENV` precedence, exit codes;
  fill the Commands section of `CLAUDE.md` from `bin/et help` (plus "run `bin/et setup` after
  pulling `Gemfile` changes"); write a lesson in `docs/lessons/` for the new `bin/et` and its
  four extra subcommands — one commit for all three (pipeline-change rule) — AC-1, AC-2, AC-3,
  AC-8
- [ ] T4 RSpec + SimpleCov: gems, `rspec:install`, the smoke specs (health, Postgres 17, Ruby
  version), CI-only coverage threshold, JSON formatter; `.gitignore` has `coverage/` — AC-4,
  AC-5
- [ ] T5 `bin/et check` (fail-fast chain with `echo` step headers); rubocop-rails-omakase,
  brakeman and bundler-audit pass on the generated app (fix offenses, do not disable cops); run
  the three AC-5 cases — AC-4, AC-5
- [ ] T6 Create the public repo `denysc4/event-tickets` and `origin`; check `config/master.key`
  is ignored and untracked; **user** pushes `main` and signs in to codecov.io once with the
  `denysc4` GitHub account; write `.github/workflows/ci.yml` and `codecov.yml`; push the branch,
  open the PR, CI green. Then:
  - T6a open Codecov's page for the PR head SHA and confirm it lists `app/` files;
  - T6b only if the OIDC upload was rejected: the **user** adds a `CODECOV_TOKEN` repo secret,
    the step switches to `token: ${{ secrets.CODECOV_TOKEN }}`, re-run, repeat T6a;
  - T6c red proof on `chore/ci-red-proof` (see Approach) — AC-6
- [ ] T7 `README.md` (replaces the generated one): name, pitch, CI + Codecov badges, Quickstart,
  links to `docs/`; badge URLs checked after T6 — AC-7
- [ ] T8 Update `docs/project.md` (Ruby 4.0; CI line = `bin/et check` in Docker + Codecov;
  Local run line = `bin/et setup` / `bin/et up`); set ADR 0001 to `accepted` — AC-8
- [ ] T9 Run AC-1 and AC-3 (including both error cases) once from a fresh state — AC-1, AC-3

## Out of scope

- Authentication, Pundit, seeds, demo accounts — step 2.
- FactoryBot, Capybara and a headless browser for system specs — step 2, with the first model
  and the first UI.
- Solid Queue in development (`ExpireOrderJob`) — step 4. Active Storage service, PDFs,
  `letter_opener` — step 5.
- Deploy (Kamal vs Render), production `Dockerfile` changes, coverage/GIFs in README beyond the
  two badges, "Design decisions" README section — step 7.
- Branch protection on `main` requiring CI, `bin/importmap audit` in `check`, a `bin/et`
  subcommand to reset the `bundle` volume after a Ruby minor upgrade — candidates for
  `docs/backlog.md`.
- Moving `docs/backlog.md` items to GitHub Issues — short path right after this PR merges.

## Open questions

Revision requested during `/et-code` (2026-11-29). Both are **decided by the user**; `/et-spec`
applies them to the ACs / Approach / Tasks, then the spec goes through `/et-critique` and the
tests through `/et-tests` again. Code so far: T1–T3 done, T4/T5 implemented but not ticked
(commit `efbfb89`).

1. **SimpleCov writes repo-relative paths.** simplecov 1.3.2 (current) writes
   `coverage/coverage.json` keys as `app/helpers/application_helper.rb` with `meta.root: "/rails"`,
   not `/rails/app/…` as the Approach assumed. Its per-file shape (`coverage → {path: {lines:
   […]}}`) is what Codecov's SimpleCov parser reads, so no path mapping is needed. User's choice:
   keep simplecov 1.3. To change: the SimpleCov and `codecov.yml` paragraphs of the Approach (drop
   `fixes: ["/rails/::"]`; decide whether `codecov.yml` is still needed at all); AC-4 check
   `"/rails/app/` → repo-relative `"app/…"` keys; AC-6 check `codecov.yml has /rails/::` → removed
   or replaced. Everything else in AC-4/AC-5 is green (`spec/smoke/skeleton.sh AC-4 AC-5` → 26
   checks, 1 failed).
2. **`bin/et up` picks a free port.** Port 3000 can be held by another local project (here a
   `dwallet` container on `0.0.0.0:3000`). User's choice:
   - `docker-compose.yml` publishes `"127.0.0.1:${ET_PORT:-3000}:3000"` (container port stays 3000);
   - `bin/et up` without `ET_PORT` takes the first port in 3000…3009 where nothing listens
     (`nc -z 127.0.0.1 <port>` fails), passes it to compose and prints `App: http://localhost:<port>`
     after the services are healthy;
   - `ET_PORT=<n> bin/et up` uses exactly that port and fails if it is taken (today's behaviour);
   - all ten taken → exit 1 with a message naming the range.
   To change: AC-3 (port-taken case → `up` starts on the next port and prints it; failure cases
   move to an explicit taken `ET_PORT` and to "all ten taken"), AC-7 Quickstart wording (open the
   URL `bin/et up` prints, usually `http://localhost:3000`), the `bin/et` and compose bullets of
   the Approach, T2/T3/T7/T9. A check-then-bind race is accepted for local dev: `up` then fails
   as it does today.

Decided earlier, at the critique gate (2026-11-29, user: `ok`, all recommendations taken): keep
`brakeman --ensure-latest` / `bundler-audit --update` in `check`; red proof on a throwaway draft
PR `chore/ci-red-proof`; Codecov via OIDC first, `CODECOV_TOKEN` only as fallback.
