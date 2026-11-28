# 01. Skeleton

**Goal:** a developer (or Claude) clones the repo, runs `bin/et setup` and `bin/et check`, and
gets a running Rails 8.1 app on Postgres 17 with RSpec, RuboCop, Brakeman, bundler-audit and a
CI that runs the same checks — with no Ruby on the host.
**Roadmap step:** [1 — Skeleton](../../roadmap.md)
**Status:** draft
**Mode:** light (smoke checks instead of feature tests, see [pipeline.md](../../pipeline.md#light-mode-roadmap-step-1-only))
**ADR:** [0001 — Develop and run CI inside Docker through `bin/et`](../../adr/0001-docker-everywhere-via-bin-et.md)

## Acceptance criteria

All are smoke checks run from the host shell; "fresh state" = no `event-tickets` containers,
images or volumes (`docker compose down -v --rmi local`).

- **AC-1 Setup.** Given a fresh state and Docker running, when `bin/et setup` runs, then it exits
  0, the dev image `event-tickets-dev` exists, and both the development and test databases exist:
  `bin/et rails runner 'puts ActiveRecord::Base.connection.select_value("SHOW server_version")'`
  prints `17.x`, and the same command prefixed with `RAILS_ENV=test` succeeds. Running `bin/et setup` a second
  time also exits 0 (idempotent).
- **AC-2 `bin/et` errors.** `bin/et` with no arguments, `bin/et help`, and `bin/et <unknown>`
  print the usage (every subcommand with a one-line description); `help` exits 0, the other two
  exit 1 and print to stderr. When the Docker daemon is unreachable, every subcommand except
  `help` exits non-zero with the message `Docker is not running` and no compose output.
- **AC-3 Up / down.** When `bin/et up` runs, it returns only after the app is healthy, and then
  `curl -fsS http://localhost:3000/up` returns 200 and `app/assets/builds/tailwind.css` exists
  (built by the `css` watcher). `bin/et logs` follows the logs. After `bin/et down` no
  `event-tickets` container is running and the `curl` fails.
- **AC-4 Check passes.** On the skeleton, `bin/et check` runs `rubocop` → `brakeman` →
  `bundler-audit` → full `rspec`, in that order, and exits 0. RSpec runs ≥2 smoke examples
  (`GET /up` → 200; the test DB is Postgres 17), SimpleCov enforces line coverage ≥ 90% and
  writes `coverage/coverage.json`.
- **AC-5 Check fails fast.** With a RuboCop offense added to any `app/` file, `bin/et check`
  exits non-zero and its output shows that brakeman, bundler-audit and rspec did not run. With a
  failing example, `bin/et check` exits non-zero. A focused run (`bin/et rspec
  spec/requests/health_spec.rb`) passes and is **not** failed by the coverage threshold.
- **AC-6 CI.** Workflow `CI` (`.github/workflows/ci.yml`) runs on every pull request and every
  push to `main`: builds the dev image with a layer cache, runs `bin/et setup` then
  `bin/et check`, then uploads `coverage/coverage.json` to Codecov. It is green on this
  feature's PR, and Codecov shows a report for the PR's head commit. The job's result is the exit
  code of `bin/et check`: a failing check makes the job red (proved once, see T6).
- **AC-7 README.** `README.md` has the project name, a one-paragraph pitch, a CI status badge
  (`https://github.com/denysc4/event-tickets/actions/workflows/ci.yml/badge.svg`) and a Codecov
  badge (`https://codecov.io/gh/denysc4/event-tickets/graph/badge.svg`), each linking to its
  page; a Quickstart (requirement: Docker; `bin/et setup`, `bin/et up`, open
  `http://localhost:3000`); and links to `docs/`. Both badge URLs return an image (HTTP 200).
  *(Error case: n/a — static content.)*
- **AC-8 Docs match reality.** The Commands section of `CLAUDE.md` lists exactly the
  subcommands `bin/et help` prints, and no longer says "Not available yet". `docs/project.md`
  says Ruby 4.0 and that CI runs `bin/et check` in Docker with Codecov. *(Error case: n/a.)*

## Approach

- **Versions.** Ruby 4.0 (latest 4.0.x patch at build time, pinned in `.ruby-version` and in
  `Dockerfile.dev`), Rails 8.1.4.1 (latest 8.1.x at build time, pinned by `Gemfile.lock`),
  PostgreSQL 17 (`postgres:17` image).
- **Bootstrap (one-off, the only raw `docker` command in this feature — `bin/et` does not exist
  yet):**
  `docker run --rm -v "$PWD":/rails -w /rails ruby:4.0 sh -c 'gem install rails -v 8.1.4.1 && rails new . --name=event_tickets --database=postgresql --css=tailwind --skip-test --skip-system-test'`.
  `rails new` does not overwrite the existing files (`CLAUDE.md`, `docs/`, `.claude/`) and does not
  `git init` inside an existing repo. Then `bundle lock --add-platform x86_64-linux aarch64-linux`
  (inside the container) so the lockfile works on Apple Silicon Docker and on the x86_64 CI runner
  (`tailwindcss-ruby` ships per-platform gems). Kamal, Thruster, Solid Queue/Cache/Cable configs
  and the production `Dockerfile` stay as generated — their use is decided in steps 4 and 7.
- **Dev containers** ([ADR 0001](../../adr/0001-docker-everywhere-via-bin-et.md)).
  `Dockerfile.dev` (new): `ruby:4.0-slim` + `build-essential libpq-dev postgresql-client libyaml-dev
  pkg-config git curl`, copies `Gemfile*` and runs `bundle install`. `docker-compose.yml` (new),
  project name `event-tickets`:
  - `db`: `postgres:17`, user/password `postgres`, named volume `pgdata`, healthcheck
    `pg_isready`; port **not** published to the host (no clash with a local Postgres).
  - `web`: `build: Dockerfile.dev`, `image: event-tickets-dev`, source bind-mounted at `/rails`,
    named volume `bundle:/usr/local/bundle`, env `DB_HOST=db DB_USER=postgres
    DB_PASSWORD=postgres`, command `rm -f tmp/pids/server.pid && bin/rails server -b 0.0.0.0 -p 3000`,
    port `3000:3000`, `depends_on: db (service_healthy)`, healthcheck `curl -fsS localhost:3000/up`.
  - `css`: same image and mounts, command `bin/rails tailwindcss:watch[always]` (`[always]` keeps
    the watcher alive without a TTY).
- **`config/database.yml`** reads `host`/`username`/`password` from `DB_HOST`/`DB_USER`/
  `DB_PASSWORD` (defaults `localhost`/`postgres`/`postgres`); `DATABASE_URL` is deliberately not
  used in dev/test (it would also redirect the test DB).
- **`bin/et`** (new, bash, `set -euo pipefail`). Checks `docker info` first (AC-2). Uses
  `docker compose run --rm` with `-T` when stdin is not a TTY (CI), and forwards `RAILS_ENV` and
  `CI` from the host environment when they are set. Subcommands:
  `help`, `build` (`docker compose build`), `setup` (`bin/setup --skip-server` in `web`, then
  `RAILS_ENV=test bin/rails db:prepare`), `up` (`docker compose up -d --wait`), `down`, `logs`,
  `rails …`, `rspec …` (with `RAILS_ENV=test`), `rubocop …`, `brakeman`, `bundle …`, `console`,
  `bash`, `check`. Beyond the list planned in `CLAUDE.md` it adds `build` (CI cache + Dockerfile
  changes), `bundle` (adding gems without host Ruby), `logs` (`up` is detached) and `help` (AC-2);
  approving this spec approves that list.
- **`bin/et check`** runs, inside one container with `CI=true RAILS_ENV=test` for the rspec step:
  `bin/rubocop` → `bin/brakeman --no-pager` → `bin/bundler-audit check --update` → `bundle exec
  rspec`, chained with `&&`; each step prints a `==> <step>` header so AC-5 can see what ran.
  Rails 8.1's `bin/ci` / `config/ci.rb` are deleted: `bin/et check` is the single entry point and
  must stop at the first failure. If `rails new` did not generate `bin/bundler-audit`, add the
  `bundler-audit` gem (group `:development, :test`) and its binstub.
- **RSpec**: `rspec-rails` (~> 8.0) and `simplecov` (`require: false`) in group
  `:development, :test`; `rails generate rspec:install`. Smoke specs (new):
  `spec/requests/health_spec.rb` (`GET /up` → 200) and `spec/db/connection_spec.rb`
  (`SHOW server_version` starts with `17.`). FactoryBot and Capybara come with the first model
  and UI (step 2).
- **SimpleCov** starts at the top of `spec/spec_helper.rb` with the `rails` profile, HTML +
  JSON formatters (`SimpleCov::Formatter::JSONFormatter`, writes `coverage/coverage.json` for
  Codecov) and `minimum_coverage 90` **only when `ENV["CI"]` is set** — so focused local runs are
  not failed by coverage (AC-5). With `CI` set, `config/environments/test.rb` (generated:
  `config.eager_load = ENV["CI"].present?`) eager-loads `app/`, so the coverage of unloaded files
  is counted the same way locally (`bin/et check`) and in CI.
- **CI** (`.github/workflows/ci.yml` replaces the generated one; generated `.github/dependabot.yml`
  stays). One job on `ubuntu-latest`, triggers `pull_request` and `push: branches: [main]`,
  `concurrency` cancels superseded runs. Steps: checkout → `docker/setup-buildx-action` →
  `docker/bake-action` building the compose `web` target with `cache-from/to: type=gha`,
  `load: true` → `bin/et setup` (reuses the loaded image) → `bin/et check` →
  `codecov/codecov-action@v5` with `use_oidc: true`, `files: coverage/coverage.json`,
  `fail_ci_if_error: false` (`permissions: id-token: write, contents: read`). The 90% gate is
  SimpleCov's, so a Codecov outage does not turn CI red.
- **GitHub repo**: Claude creates `denysc4/event-tickets` (public, empty) with `gh repo create`,
  adds `origin`. `main` is pushed **by the user** (`! git push -u origin main`), because Claude
  never pushes to `main`; then Claude pushes `feat/01-skeleton` and opens the PR.
- **Invariants:** untouched — no seats, check-ins, money, QR tokens or jobs in this step.
  Postgres 17 (CHECK constraints, row locks, unique indexes) is what steps 4–6 rely on.
- **Pundit / new tables:** none. The only endpoint is Rails' built-in `GET /up`
  (`Rails::HealthController`), public by design.

## Tasks

- [ ] T1 Bootstrap the Rails 8.1 app on Ruby 4.0 in a one-off container (command above); add
  linux platforms to `Gemfile.lock`; delete `bin/ci` and `config/ci.rb` if generated — AC-1, AC-4
- [ ] T2 `Dockerfile.dev`, `docker-compose.yml` (`db`, `web`, `css`, volumes `pgdata`, `bundle`,
  healthchecks); `config/database.yml` reads `DB_HOST`/`DB_USER`/`DB_PASSWORD` — AC-1, AC-3
- [ ] T3 `bin/et` with all subcommands from the Approach, Docker check, TTY detection,
  usage/exit codes — AC-1, AC-2, AC-3, AC-5
- [ ] T4 RSpec + SimpleCov: gems, `rspec:install`, the two smoke specs, CI-only coverage
  threshold, JSON formatter; `.gitignore` has `coverage/` — AC-4, AC-5
- [ ] T5 `bin/et check` (fail-fast chain with step headers); rubocop-rails-omakase, brakeman and
  bundler-audit pass on the generated app (fix offenses, do not disable cops) — AC-4, AC-5
- [ ] T6 Create the public repo `denysc4/event-tickets` and `origin`; **user** pushes `main` and
  signs in to codecov.io once with the `denysc4` GitHub account; write `.github/workflows/ci.yml`;
  push the branch, open the PR, CI green, Codecov report present. Prove red once: a temporary
  commit with a failing example makes CI red, then revert it — AC-6
- [ ] T7 `README.md`: name, pitch, CI + Codecov badges, Quickstart, links to `docs/` — AC-7
- [ ] T8 Fill the Commands section of `CLAUDE.md` from `bin/et help`; update `docs/project.md`
  (Ruby 4.0; CI = `bin/et check` in Docker + Codecov; local run = `bin/et setup` / `bin/et up`)
  — AC-8

## Out of scope

- Authentication, Pundit, seeds, demo accounts — step 2.
- FactoryBot, Capybara and a headless browser for system specs — step 2, with the first model
  and the first UI.
- Solid Queue in development (`ExpireOrderJob`) — step 4. Active Storage service, PDFs,
  `letter_opener` — step 5.
- Deploy (Kamal vs Render), production `Dockerfile` changes, coverage/GIFs in README beyond the
  two badges, "Design decisions" README section — step 7.
- Branch protection on `main` requiring CI, `bin/importmap audit` in `check` — candidates for
  `docs/backlog.md`.
- Moving `docs/backlog.md` items to GitHub Issues — short path right after this PR merges.

## Open questions

- _none_
