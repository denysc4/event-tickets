# 01. Skeleton

**Goal:** a developer (or Claude) clones the repo, runs `bin/et setup` and `bin/et check`, and
gets a running Rails 8.1 app on Postgres 17 with RSpec, RuboCop, Brakeman, bundler-audit and a
CI that runs the same checks — with no Ruby on the host.
**Roadmap step:** [1 — Skeleton](../../roadmap.md)
**Status:** approved (revision 4, 2026-11-30, critique rounds 6–7, approved at the fourth gate 2026-11-30: `bin/et up` checks `web` and `css` health after
compose returns, T8b, the user's decision A after `/et-tests` revision 3. Revision 3 — AC-3
stderr wording, critique round 5, `bin/et` unsets `COMPOSE_PROJECT_NAME` — was approved at the
third gate 2026-11-29.
Revision 2 — SimpleCov paths, free port for `bin/et up`, critique rounds 3–4 — was approved at
the second gate 2026-11-29)
**Mode:** light (smoke checks instead of feature tests, see [pipeline.md](../../pipeline.md#light-mode-roadmap-step-1-only))
**ADR:** [0001 — Develop and run CI inside Docker through `bin/et`](../../adr/0001-docker-everywhere-via-bin-et.md)

## Acceptance criteria

All are smoke checks run from the host shell, with `CI` unset unless stated. **"Fresh state"** =
`docker compose down -v` in the working copy (removes containers and volumes), then
`docker rmi event-tickets-dev` (`--rmi local` would keep the tagged dev image; `--rmi all` would
also remove `postgres:17`, which another local project may be using, so `down` could fail —
pulling Postgres is not what AC-1 proves), then a fresh `git clone` of the branch into a temporary directory (so no gitignored
build output, `tmp/`, `log/` or `config/master.key` from the working copy). Both copies share
the compose project name `event-tickets`. The smoke script runs with `COMPOSE_PROJECT_NAME`
unset: compose lets it override the file's `name:`, so a value left exported from another
project would make the raw `down -v` delete that project's volumes.

- **AC-1 Setup.** Given a fresh state and Docker running (`docker image inspect
  event-tickets-dev` fails), when `bin/et setup` runs, then it exits 0, the image
  `event-tickets-dev` now exists (built from `Dockerfile.dev` in this run), and both the
  development and test databases exist:
  `bin/et rails runner 'puts ActiveRecord::Base.connection.select_value("SHOW server_version")'`
  prints `17.x`, and the same command prefixed with `RAILS_ENV=test` succeeds. Running `bin/et setup` a second
  time also exits 0 (idempotent).
- **AC-2 `bin/et` errors.** `bin/et` with no arguments, `bin/et help`, and `bin/et <unknown>`
  print the usage (every subcommand with a one-line description) and never invoke the `docker`
  binary (checked with a `docker` stub first on `PATH` that fails on any call); `help`
  exits 0 and prints to stdout, the other two exit 1 and print to stderr. When the Docker daemon
  is unreachable (simulated with `DOCKER_HOST=unix:///nonexistent`), every other subcommand
  (e.g. `bin/et rspec`) exits 1 with `Docker is not running` on stderr and no compose output.
- **AC-3 Up / down.** Given a fresh state after `bin/et setup` and `ET_PORT` unset, let `<P>` be
  the lowest port in 3000–3009 on which nothing accepts a TCP connection at `127.0.0.1` (other
  local projects may hold some; the smoke script computes it independently of `bin/et`, with
  `nc -z 127.0.0.1 <port>`). When `bin/et up` runs, it returns only after both `web` and
  `css` are healthy and its last stdout line is `App: http://127.0.0.1:<P>`. Then
  `curl -fsS http://127.0.0.1:<P>/up` returns 200, `web` publishes only `127.0.0.1:<P>`
  (`docker ps --format '{{.Ports}}'` for `web` shows `127.0.0.1:<P>->3000/tcp` and no
  `0.0.0.0` / `[::]` binding), every stderr line of `up` is a compose progress line
  (`Container …`, `Network …`, `Volume …`, `Image …` — compose writes its progress to stderr)
  and none comes from `bin/et` itself (no `Connection refused` or other probe noise — `up` runs
  after `setup`, so there is no image build output; the prefix list is confirmed in T9, and
  another compose line seen there, e.g. `[+] Running` or a `WARN` line, extends the list here
  and in `spec/smoke/skeleton.sh` together — it is not a `bin/et` bug), and
  `app/assets/builds/tailwind.css` exists and is non-empty (built by the `css` watcher —
  `setup` does not build CSS, so the file can come only from the watcher). A second `bin/et up`
  while the services run exits 0 and prints the same `<P>`. After `bin/et down` no
  `event-tickets` container is running and the `curl` fails.
  *Port cases* — a port is "held" by `nc -lk 127.0.0.1 <port>` (macOS BSD `nc`; `-k`: a plain `nc -l` exits
  after the first connection, which the probe itself makes). Each case starts with `bin/et down`
  (a failed bind leaves `db`/`css` running) and nothing of this project listening:
  - `<P>` held → `bin/et up` exits 0 and prints a port above `<P>`, which answers `/up` with 200
    (skipped when `<P>` is 3009 — then the all-held case covers it);
  - `ET_PORT=<P>` with `<P>` held → exits non-zero and the output names the failed port bind
    (`address already in use` / `port is already allocated`);
  - each of `ET_PORT=abc`, `0`, `65536`, `08` → exits 1 with `ET_PORT must be a port number
    (1-65535)` on stderr, and no `event-tickets` container is started; `ET_PORT=` (empty) acts
    as unset;
  - every port in 3000–3009 held (ports other programs already use count as held) → exits 1
    with `No free port in 3000-3009` and `ET_PORT` named on stderr, and no `event-tickets`
    container is started.

  *Unhealthy case:* after `bin/et down` and `rm -f app/assets/builds/tailwind.css` (the bind
  mount keeps the file from the happy path, which would make `css` healthy), with the `css`
  command replaced by `["sleep", "infinity"]` through an override file in the scratchpad
  (`COMPOSE_FILE=docker-compose.yml:<override>`, which `bin/et` passes on to compose — the
  tracked `docker-compose.yml` is never edited), `bin/et up` exits non-zero within
  ~130 s (the 120 s `--wait-timeout` plus start-up) and prints no `App:` line. That holds even
  when compose itself exits 0 at the timeout, which Compose v5.0.2 did in 1 of 5 runs (test
  plan, *Compose wait timeout*). The stderr message is not pinned here: compose's own timeout
  message on the usual path, `css is not healthy` on the exit-0 path.

  *Post-check cases (revision 4):* compose returns 0 while a service is not `healthy`. These
  are deterministic ways to reach the state that the exit-0 timeout reaches by chance. Each
  starts with `bin/et down` and uses an override in the scratchpad:
  - *still starting:* an override gives both `web` and `css` `command: ["sleep", "infinity"]`
    and `healthcheck.start_period: 300s`, keeping their real probes. Probe failures inside the
    start period do not count, so both stay `starting`. Then `bin/et up --wait=false` runs: the
    flag comes after `--wait` in the compose call and the last one wins (checked on Compose
    v5.0.2: exit 0 after ~2 s, `web` and `css` both `starting`). → `bin/et up` exits 1, stderr
    has `web is not healthy` (`web` is checked first), stdout has no `App:` line. `--wait=false`
    is only the test's way in, not a supported flag (see Approach);
  - *no healthcheck, `css`:* `css` runs `sleep infinity` with `healthcheck: disable: true`, so
    compose counts the running container as ready and its `Health` is empty → exits 1,
    `css is not healthy` on stderr, no `App:` line;
  - *no healthcheck, `web`:* `web` with `healthcheck: disable: true`, `css` the real watcher →
    exits 1, `web is not healthy` on stderr, no `App:` line;
  - *one-off running:* no override. While `docker compose run --rm -T web sleep 120` runs in the
    background, `bin/et up` exits 0 and prints `App:`. The one-off inherits `web`'s healthcheck
    and stays `starting`, so the post-check must not count it.

  These cases stand in for the exit-0 timeout, which T9 does not need to catch: a T9 run where
  compose exits non-zero at the timeout is enough.

  *Project name case:* with `COMPOSE_PROJECT_NAME=et-smoke-other` exported, `bin/et up` exits 0
  and every container carries the label `com.docker.compose.project=event-tickets`
  (`docker ps -aq --filter label=com.docker.compose.project=et-smoke-other` is empty, so none
  in any state). While the stack runs, a second `bin/et up` exits 0
  with the same port, and `bin/et rails runner` reaches `event_tickets_development`, both with
  the variable still exported. `bin/et down` then leaves nothing of either project running.

  The cases run from `spec/smoke/skeleton.sh` (written by `/et-tests`), which holds ports with
  background `nc -lk` processes and kills them on exit. The script targets the macOS dev host
  (BSD `nc`, bash 3.2); CI does not run it.
- **AC-4 Check passes.** On the skeleton, `bin/et check` runs `rubocop` → `brakeman` →
  `bundler-audit` → full `rspec`, in that order, and exits 0. RSpec runs the three smoke examples
  (`spec/requests/health_spec.rb`: `GET /up` → 200; `spec/smoke/environment_spec.rb`: the test DB
  is Postgres 17, and `RUBY_VERSION` equals `.ruby-version`), SimpleCov enforces line coverage
  ≥ 90% and writes `coverage/coverage.json`, whose file keys are repo-relative (`app/…`, none
  starting with `/`), so Codecov matches them to repo files without a path fix.
- **AC-5 Check fails fast.** Each case is a temporary change, reverted after the check
  (`spec/smoke/skeleton.sh` backs the files up and restores them from an `EXIT` trap, so an
  interrupted run leaves the tree as it was):
  - `def smoke_offense = 'single quotes'` in `app/helpers/application_helper.rb`
    (`Style/StringLiterals`, enforced by omakase) → `bin/et check` exits non-zero and its output
    has the `==> rubocop` header but no `==> brakeman`, `==> bundler-audit` or `==> rspec`;
  - `expect(1).to eq(2)` in `spec/requests/health_spec.rb` → exits non-zero;
  - a never-called `def smoke_uncovered` in `app/helpers/application_helper.rb` whose body is
    15 lines of `puts "line N"` (rubocop-clean, so the chain reaches it: the output has the
    `==> rspec` header) → exits non-zero and prints SimpleCov's minimum-coverage message. Deterministic: the
    skeleton's baseline with `CI=true` is 10 / 10 lines (measured 2026-11-29 during critique);
    the method makes it 11 / 26 (~42%), far below 90%.
  A focused run (`bin/et rspec spec/requests/health_spec.rb`) on the clean tree passes and is
  **not** failed by the coverage threshold.
- **AC-6 CI.** Workflow `CI` (`.github/workflows/ci.yml`) runs on every pull request and every
  push to `main`: builds the dev image with a layer cache, runs `bin/et setup` then
  `bin/et check`, then uploads `coverage/coverage.json` to Codecov. It is green on this
  feature's PR (the job only — with `fail_ci_if_error: false` a rejected upload stays green, so
  AC-6 is not met until T6a passes), and Codecov's web UI for the PR's head commit shows a report that lists files
  under `app/` (proves Codecov reads simplecov 1.3's repo-relative paths; there is no
  `codecov.yml`). The job's result is the exit code of `bin/et check`: a failing check makes the
  job red (proved once, see T6).
- **AC-7 README.** `README.md` has the project name, a one-paragraph pitch, a CI status badge
  (`https://github.com/denysc4/event-tickets/actions/workflows/ci.yml/badge.svg`) and a Codecov
  badge (`https://codecov.io/gh/denysc4/event-tickets/graph/badge.svg`), each linking to its
  page; a Quickstart (requirement: Docker; `bin/et setup`, `bin/et up`, open the URL it prints —
  `http://127.0.0.1:3000` unless that port is taken); and links to `docs/`. Checked after T6a
  (the repo exists and Codecov has one upload — before that its badge URL may not serve an SVG):
  both badge URLs return HTTP 200 with an SVG body. The badges show a real status
  only after the PR merges to `main` — that is not part of this AC. *(Error case: n/a — static
  content.)*
- **AC-8 Docs match reality.** In the Commands section of `CLAUDE.md`, every subcommand name
  `bin/et help` prints appears in a backticked `bin/et <name>`, and no other `bin/et <name>`
  appears — `<name>` is the first word after `bin/et`, so `bin/et rails runner '…'` counts as
  `rails` (rows may group names, e.g. `up` / `down`). Neither `bin/et help` nor the section
  names a fixed app URL such as `http://localhost:3000` (the port varies; `up` prints it). The
  section says to run `bin/et setup` after pulling `Gemfile` changes,
  mentions `ET_PORT` (the `up` port override), and no longer says "Not available yet".
  `docs/project.md` says Ruby 4.0; its CI line says CI runs `bin/et check` in Docker with Codecov
  (no "Postgres service container"); its Local run line says `bin/et setup` / `bin/et up` (no
  `docker compose up` or `bin/setup`). ADR 0001 is
  `accepted`. *(Error case: n/a.)*

## Approach

- **Versions.** Ruby 4.0 (latest 4.0.x patch at build time), Rails 8.1 (latest 8.1.x patch at
  build time, pinned by `Gemfile.lock`), PostgreSQL 17 (`postgres:17` image). The Ruby patch is
  pinned in two places — `.ruby-version` and `ARG RUBY_VERSION=4.0.x` in `Dockerfile.dev`
  (`FROM ruby:${RUBY_VERSION}-slim`) — and the smoke spec fails `check` when they differ. The
  bootstrap command installs `'~> 8.1.0'`; installed in T1: **Ruby 4.0.10, Rails 8.1.4.1,
  Bundler 4.0.20** (`rails new` already listed `x86_64-linux(-gnu)` and `aarch64-linux-gnu` in
  `Gemfile.lock`, each with a `tailwindcss-ruby` platform gem, so no `--add-platform` was
  needed); installed in T4: **rspec-rails 8.1.0, simplecov 1.3.2**. **Fallback:** if a required gem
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
    `pgdata`, healthcheck `["CMD", "pg_isready", "-U", "postgres", "-h", "127.0.0.1"]`
    (`interval: 2s`, `retries: 15`); port **not** published to the host (no clash with a local
    Postgres). `-h` makes the probe use TCP: on a fresh volume the image's entrypoint first runs
    a socket-only temporary server for init, and a socket probe can report healthy then, before
    `web` can reach `db:5432` — every CI run starts from a fresh volume.
  - `web`: `<<: *app`, source bind-mounted at `/rails`, named volume `bundle:/usr/local/bundle`,
    env `DB_HOST=db DB_USER=postgres DB_PASSWORD=postgres`, command
    `["sh", "-c", "rm -f tmp/pids/server.pid && exec bin/rails server -b 0.0.0.0 -p 3000"]`
    (exec form — a plain string is not run through a shell), port
    `"127.0.0.1:${ET_PORT:-3000}:3000"` (loopback only: the dev server shows full error pages, so
    it must not be reachable from the local network; the host port comes from `ET_PORT`, which
    `bin/et up` sets — `run` publishes no ports and `down` ignores it),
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
  - `setup` — in `web`: `bundle check || bundle install` →
    `RAILS_ENV=development bin/rails db:prepare` → `RAILS_ENV=test bin/rails db:prepare` (both
    explicit: a forwarded `RAILS_ENV=test` must not leave the development DB unprepared). Explicit chain instead of the generated `bin/setup`
    (which also starts a server and clears logs); `bin/setup` stays as generated but `bin/et`
    does not call it. Re-run after pulling `Gemfile` changes;
  - `up` — picks the host port, then `ET_PORT=<port> docker compose up -d --wait
    --wait-timeout 120 "$@"` (not `exec`, so it can print afterwards) and on success prints
    `App: http://127.0.0.1:<port>` as the last stdout line (not `localhost`: clients try `::1`
    first, which may be another program the `127.0.0.1` probe does not see); on failure it exits
    with compose's code. *Revision 4:* when compose returns 0, it checks `web` and then `css`
    with `docker compose ps --format '{{.Health}}' <service>` (stderr to `/dev/null`). The call
    goes inside `|| h=""`, as step 2 does for `docker compose port`, so a failing `ps` reaches
    the message under `set -e` instead of ending the script silently. It is plain `ps`, never
    `ps -a`: on Compose v5.0.2 plain `ps web` lists only `event-tickets-web-1`, while `-a` also
    lists one-off `bin/et rails/console/check` containers, which inherit `web`'s healthcheck and
    stay `starting` (checked 2026-11-30; AC-3 one-off case). It runs whatever the port's source
    (step 1, 2 or 3 below). The first service whose output is
    anything but exactly `healthy` gets `<service> is not healthy (bin/et logs <service>)` on
    stderr and exit 1, with no URL. That includes `starting`, `unhealthy`, empty (no
    healthcheck, or the container is not running) and a failing `ps` call. The stack is left
    running for `bin/et logs`, and `bin/et down` stops it. Checked on Compose v5.0.2
    (2026-11-30): `{{.Health}}` prints `healthy` for a healthy service (the `Health` key of
    `ps --format json`), and nothing with exit 0 for a stopped one. An unknown service makes
    `ps` exit 1. Why: compose's own `--wait` cannot be trusted alone. Compose v5.0.2 once
    exited 0 when the 120 s timeout expired, and it counts a service without a healthcheck as
    ready. The check adds no stderr line on success, so AC-3's compose-only stderr rule holds.
    `up` starts the whole stack and always waits for it. Its args are compose flags
    (`bin/et help`: `up [flags]`). Service names (`bin/et up db`) and flags that start or wait
    for nothing (`--wait=false`, `--no-start`, `--dry-run`, `--help`) are not supported: with the
    post-check they fail on `web`, and no code is added for them. The port, in order:
    1. `ET_PORT` set and non-empty (empty counts as unset, as in compose's `${ET_PORT:-3000}`)
       → it must match `^[1-9][0-9]{0,4}$` and then `(( 10#$p <= 65535 ))` (the regex first, so
       `08` is not read as octal and a 20-digit value cannot overflow), else `ET_PORT must be a port number
       (1-65535)` on stderr and exit 1 before compose runs; used as is, so a taken port fails in
       compose's bind (the explicit choice is never second-guessed);
    2. this project's `web` is running → reuse its port (`docker compose port web 3000` prints
       `127.0.0.1:<port>`; it exits 1 when `web` is not running, so it runs inside an `if` —
       `set -e` must not end the script). The parsed port must pass the same check as `ET_PORT`; any other output (empty, a stopped or recreating container) falls
       through to step 3. A `web` that is restarting or unhealthy but still publishes a port is
       reused on purpose: `up` recreates nothing and waits for health again. Without this step a
       second `up` would see its own server on the port, pick the next one and recreate `web`;
    3. otherwise the first port in 3000–3009 where bash's
       `(exec 3<>/dev/tcp/127.0.0.1/<port>) 2>/dev/null` fails, i.e. nothing listens (stderr
       silenced: bash prints `Connection refused` for every free port). A bash builtin: no external tool, ~3 ms per port on bash
       3.2 (checked 2026-11-29). None free → `No free port in 3000-3009; set ET_PORT=<port>` on
       stderr, exit 1, before compose runs.

    Only `127.0.0.1` is probed: that is the address `web` binds, and wildcard listeners (Docker
    Desktop publishes `*:3000`) answer there too. A listener on `::1` only is not seen; that is
    harmless because the printed URL names `127.0.0.1`. Accepted: a port taken between the probe and the bind makes `up` fail as it does with a
    taken `ET_PORT`;
  - `down`, `logs` (`docker compose logs -f`, follows the logs of the detached services);
  - `rails …`, `rspec …`, `rubocop …`, `brakeman`, `console`, `bash`;
  - `bundle …` — runs `bundle` in `web`: gems install into the `bundle` volume and
    `Gemfile`/`Gemfile.lock` change on the bind mount, so no rebuild is needed;
  - `check` (below).

  Beyond the list planned in `CLAUDE.md` it adds `build` (CI cache + Dockerfile changes),
  `bundle` (adding gems without host Ruby), `logs` (`up` is detached) and `help` (AC-2);
  `COMPOSE_FILE` and other compose env vars pass through untouched, except
  `COMPOSE_PROJECT_NAME`, which `bin/et` unsets so the file's `name: event-tickets` always wins
  (an exported value from another project would otherwise point every subcommand at that
  project's containers and DBs);
  approving this spec approves that list. `bin/et` and `CLAUDE.md` are pipeline files, so T3
  commits `bin/et`, the `CLAUDE.md` Commands section and a lesson together; T3a does the same for
  the port selection (`bin/et`, `ET_PORT` in Commands, a paragraph added to the T3 lesson).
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
  Codecov; simplecov 1.3 keys it by repo-relative path — `app/…`, root in `meta.root: "/rails"` —
  with per-file `lines` arrays, the shape Codecov's SimpleCov parser reads; checked on 1.3.2 in
  T4) and `minimum_coverage 90` **only when `ENV["CI"]` is set** — so focused local runs are
  not failed by coverage (AC-5). Below the threshold SimpleCov exits non-zero from `at_exit`,
  which fails the `&&` chain (proved by AC-5). With `CI` set, `config/environments/test.rb`
  (generated: `config.eager_load = ENV["CI"].present?`) eager-loads `app/`, so the coverage of
  unloaded files is counted the same way locally (`bin/et check`) and in CI.
- **CI** (`.github/workflows/ci.yml` is rewritten whole: the generated `scan_ruby`, `scan_js`,
  `lint`, `test` and `system-test` jobs go — they set up Ruby on the runner — and no other
  workflow file is added; generated `.github/dependabot.yml` stays). One job on `ubuntu-latest`, triggers `pull_request` and `push: branches: [main]`,
  `timeout-minutes: 20` (a hung network fetch must not hold a runner for the 6 h default),
  `concurrency: { group: ci-${{ github.ref }}, cancel-in-progress: ${{ github.event_name ==
  'pull_request' }} }` (superseded PR runs are cancelled; `main` runs never are, so the badge
  never shows "cancelled"). `permissions: { id-token: write, contents: read }`. Steps:
  Action majors: the current ones at T6, recorded here like the gem versions — at least
  `actions/checkout@v6` (the generated file already uses it; v4 runs on the retiring Node 20).
  Used in T6 (latest releases on 2026-11-29): `actions/checkout@v7`, `docker/setup-buildx-action@v4`,
  `docker/bake-action@v7`, `codecov/codecov-action@v7` — every input below exists in those
  versions' `action.yml`.
  1. `actions/checkout` (current major, ≥ v6);
  2. `docker/setup-buildx-action` (current major);
  3. `docker/bake-action` (current major, ≥ v6) with `source: .`, `files: docker-compose.yml`, `targets: web`,
     `load: true`, `set: |` `*.cache-from=type=gha` / `*.cache-to=type=gha,mode=max` — the
     compose `image:` tags the result `event-tickets-dev`;
  4. `bin/et setup` — `docker compose run` finds `event-tickets-dev` and does not rebuild; a
     mismatch only costs a rebuild (slow, not red), visible as a `Building web` line in the log;
  5. `bin/et check`;
  6. `codecov/codecov-action` (current major, ≥ v5) with `use_oidc: true`, `files: coverage/coverage.json`,
     `disable_search: true` (upload only that file, not `.resultset.json`),
     `fail_ci_if_error: false`.

  No `codecov.yml`: the report paths already are repo paths, and nothing else needs
  configuring. Codecov's default commit statuses (`codecov/project`, `codecov/patch`) may appear
  on the PR; they are informational here — AC-6 counts only the `CI` workflow and `main` has no
  branch protection yet. The 90% gate is SimpleCov's, so a Codecov outage or format change does
  not turn CI red — which is why AC-6 checks the Codecov page by hand once (that page is also
  the only proof that Codecov parses the simplecov 1.3 format; if it lists no `app/` files,
  stop and ask the user).
- **GitHub repo**: Claude creates `denysc4/event-tickets` (public, empty; `gh` is logged in as
  `denysc4`, the name is free — checked during critique) with `gh repo create`, adds `origin`.
  Before the first push: `git ls-files config/master.key` is empty and
  `git check-ignore config/master.key` succeeds. `main` is pushed **by the user**
  (`! git push -u origin main`), because Claude never pushes to `main`; then Claude pushes
  `feat/01-skeleton` and opens the PR.
- **File ownership:** the containers run as root and write `log/`, `tmp/`, `coverage/` and
  `app/assets/builds/` on the bind mount. Accepted without `user:`: Docker Desktop on macOS maps
  them to the host user, and on the CI runner the files stay world-readable for the Codecov
  step, which only reads them.
- **Red proof** (AC-6): on a throwaway branch `chore/ci-red-proof` cut from `feat/01-skeleton`,
  one commit with `expect(1).to eq(2)`, pushed as a draft PR; once its CI is red, the PR is
  closed and the branch deleted. The feature PR's history stays clean.
- **Invariants:** untouched — no seats, check-ins, money, QR tokens or jobs in this step.
  Postgres 17 (CHECK constraints, row locks, unique indexes) is what steps 4–6 rely on.
- **Pundit / new tables:** none. The only endpoint is Rails' built-in `GET /up`
  (`Rails::HealthController`), public by design.

## Tasks

Order: T1 → T2 → T3 → T3a → T4 → T5 → T6 → T7 → T8 → T8a → T8b → T9 (each needs the previous ones; T4/T5
were started before T3a was added — commit `efbfb89` — and finished after it in `3125b75`).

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
- [x] T3a Free port for `bin/et up`: `docker-compose.yml` publishes
  `127.0.0.1:${ET_PORT:-3000}:3000` and the `db` healthcheck gets `-h 127.0.0.1` (a T2 fix-up
  found in critique round 3); `bin/et up` validates `ET_PORT`, reuses a running `web`'s
  port (validated), else probes 3000–3009 with stderr silenced, prints
  `App: http://127.0.0.1:<port>`; `help` describes it without a fixed URL; the `CLAUDE.md`
  Commands row for `up` mentions `ET_PORT` and drops `http://localhost:3000`; add a paragraph to
  `docs/lessons/2026-11-29-bin-et-entry-point.md` — one commit (pipeline-change rule) — AC-3,
  AC-8
- [x] T4 RSpec + SimpleCov: gems, `rspec:install`, the smoke specs (health, Postgres 17, Ruby
  version), CI-only coverage threshold, JSON formatter (repo-relative keys; the
  `spec/spec_helper.rb` comment no longer mentions `codecov.yml` or `/rails/` paths);
  `.gitignore` has `coverage/` — AC-4, AC-5
- [x] T5 `bin/et check` (fail-fast chain with `echo` step headers); rubocop-rails-omakase,
  brakeman and bundler-audit pass on the generated app (fix offenses, do not disable cops); run
  the three AC-5 cases — AC-4, AC-5
- [x] T6 Create the public repo `denysc4/event-tickets` and `origin`; check `config/master.key`
  is ignored and untracked; **user** pushes `main` and signs in to codecov.io once with the
  `denysc4` GitHub account; rewrite `.github/workflows/ci.yml` (generated jobs removed, no
  `codecov.yml`); push the branch,
  open the PR, CI green. Then:
  - T6a open Codecov's page for the PR head SHA and confirm it lists `app/` files;
  - T6b only if the OIDC upload was rejected: the **user** adds a `CODECOV_TOKEN` repo secret,
    the step switches to `token: ${{ secrets.CODECOV_TOKEN }}`, re-run, repeat T6a;
  - T6c red proof on `chore/ci-red-proof` (see Approach) — AC-6
- [x] T7 `README.md` (replaces the generated one): name, pitch, CI + Codecov badges, Quickstart,
  links to `docs/`; the Quickstart says to open the URL `bin/et up` prints; badge URLs checked
  after T6 — AC-7
- [x] T8 Update `docs/project.md` (Ruby 4.0; CI line = `bin/et check` in Docker + Codecov;
  Local run line = `bin/et setup` / `bin/et up`); set ADR 0001 to `accepted` and add "one
  checkout per machine" (the fixed `event-tickets` project name is shared by every checkout and
  worktree) to its Consequences — AC-8
- [ ] T8a `bin/et` unsets `COMPOSE_PROJECT_NAME` once, right after its `cd` to the repo root and
  before any compose call (revision 3, critique round 5). A `COMPOSE_PROJECT_NAME` in a `.env`
  file is out of scope: there is none, and `.env` is gitignored; add a paragraph to `docs/lessons/2026-11-29-bin-et-entry-point.md` — one commit
  (pipeline-change rule) — AC-3
- [ ] T8b `bin/et up` checks `web` and `css` health after compose returns 0 (revision 4, the
  user's decision A of 2026-11-30); add a paragraph to
  `docs/lessons/2026-11-29-bin-et-entry-point.md` and a third occurrence to
  `docs/lessons/2026-11-29-verify-tool-output-assumptions.md` (compose's exit code after
  `--wait-timeout`) — one commit (pipeline-change rule); `bin/et help` says `up [flags]`.
  After T8a and T8b: `bin/et check` and a push to the PR. CI runs `bin/et check`, not `up`, so
  CI's compose version does not affect the post-check — AC-3
- [ ] T9 Run AC-1 and AC-3 (the four port cases, the project name case, the unhealthy case and the four post-check cases) once from a fresh
  state with one `spec/smoke/skeleton.sh AC-1 AC-3` run (~10 min). A failure → fix it, commit,
  re-run that same command (a new fresh state), not single cases. Last task on purpose: the
  fresh state wipes the dev volumes and image, so it runs after T6–T8b are checked and
  committed (the script clones HEAD) — AC-1, AC-3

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

- _none_.

## Decisions

- Decided at the fourth critique gate (2026-11-30, user: `ok`, recommendation taken):
  **what `bin/et up` accepts** — the whole stack, always waiting; args are compose flags
  (`up [flags]`); service names and flags that start or wait for nothing are unsupported.
- Revision 4 (2026-11-30, decided by the user after `/et-tests` revision 3 found it):
  **compose's `--wait` exit code.** In AC-3's unhealthy case, `docker compose up -d --wait
  --wait-timeout 120` exited 0 after the timeout in 1 of 5 runs (2 through `bin/et`, 3 raw;
  Compose v5.0.2, Engine 29.2.1). `bin/et up` then printed the URL with `css` never healthy.
  Chosen, option A: `bin/et up` checks `web` and `css` health itself (T8b, AC-3 no-healthcheck
  cases). Not chosen, option B: accept the case as flaky and re-run AC-3 in T9, which would hide
  an `up` that reports success on an unhealthy stack.
- Decided at the third critique gate (2026-11-29, user: `ok`, recommendation taken):
  **`COMPOSE_PROJECT_NAME`** — `bin/et` unsets it (T8a, AC-3 project name case); the file's
  `name:` stays the single source until the backlog's per-checkout name replaces it. Not
  chosen: relying on "one checkout per machine" alone.
- Revision 3 (2026-11-29, decided by the user after `/et-tests` revision 2 flagged it as
  a spec deviation): AC-3's "`up` prints nothing on stderr" could not pass —
  `docker compose up -d --wait` writes its progress lines to stderr. AC-3 now allows exactly
  those lines and nothing from `bin/et`, which is what `no_probe_noise` in
  `spec/smoke/skeleton.sh` already checks. Not chosen: `bin/et up` sending compose's stderr to
  stdout, which would hide compose errors from stderr. No code or task change.
- Decided at the second critique gate (2026-11-29, user: `ok`, both recommendations
  taken):
  - **Port selection:** keep the revision-2 design (probe 3000–3009, reuse a running `web`'s
    port, `ET_PORT` override) instead of `127.0.0.1::3000` + `docker compose port`: the URL
    stays stable across restarts, and AC-3 covers the logic.
  - **Shared compose project name:** keep `name: event-tickets` for step 1. T8 writes "one
    checkout per machine" into ADR 0001's Consequences; a per-checkout project name
    (`COMPOSE_PROJECT_NAME` from the directory) is in `docs/backlog.md`.
- Revision 2 (2026-11-29, decided by the user during `/et-code`, applied here): keep
  simplecov 1.3 with its repo-relative paths and drop the `/rails/` mapping and `codecov.yml`;
  `bin/et up` picks the first free port in 3000–3009, `ET_PORT` overrides. Why the revision:
  [lesson](../../lessons/2026-11-29-verify-tool-output-assumptions.md).
- Decided at the first critique gate (2026-11-29, user: `ok`, all recommendations taken): keep
  `brakeman --ensure-latest` / `bundler-audit --update` in `check`; red proof on a throwaway
  draft PR `chore/ci-red-proof`; Codecov via OIDC first, `CODECOV_TOKEN` only as fallback.
