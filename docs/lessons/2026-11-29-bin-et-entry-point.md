# `bin/et` is the single entry point, with four more subcommands than planned

**Context:** roadmap step 1, `/et-code 01-skeleton`, task T3.

**What happened:** `bin/et` now exists. `CLAUDE.md` had planned `up | down | setup | rails |
rspec | rubocop | brakeman | console | bash | check`; the approved spec added `help`, `build`,
`bundle` and `logs`, and the Commands section of `CLAUDE.md` now lists all fourteen.

**Why:** the host has no usable Ruby, so every operation needs a `bin/et` form or it turns into
a raw `docker compose …` command that drifts between people, Claude and CI.
- `help` — AC-2: usage must be printed without touching Docker.
- `build` — CI builds the image with a layer cache first; `setup` must not rebuild, so a
  rebuild after a `Dockerfile.dev` change needs its own command.
- `bundle` — adding a gem without host Ruby; it writes `Gemfile.lock` on the bind mount and the
  gem into the `bundle` volume, so no rebuild.
- `logs` — `up` is detached (`--wait`), so the server output is no longer on screen.

Two details are easy to break: usage and the unknown-command error come **before** the Docker
check (so `bin/et help` works with Docker down), and `docker compose run` gets `-T` unless both
stdin and stdout are TTYs (otherwise CI and `bin/et check | tee` get control characters).
`bin/et` runs on macOS `/bin/bash` 3.2: no `mapfile`, and an empty array under `set -u` needs
`${a[@]+"${a[@]}"}`.

**Change:** `bin/et` added; `CLAUDE.md` → Commands filled from `bin/et help`
(`spec/smoke/skeleton.sh AC-8` checks the two stay equal). Same commit as this lesson.

**Later (T3a, spec revision 2):** `bin/et up` no longer assumes port 3000 — another local project
held 3000 and 3001, so the fixed `127.0.0.1:3000` publish made `up` fail with
`port is already allocated`. `up` now picks the port (`ET_PORT` if set and valid; else the port
this project's running `web` already publishes, so a second `up` recreates nothing; else the
first of 3000–3009 where a bash `/dev/tcp` connect to `127.0.0.1` fails) and prints
`App: http://127.0.0.1:<port>` as its last line. The docs no longer name a fixed URL. Easy to
break: validate `ET_PORT` with the regex before the arithmetic (`08` is octal, 20 digits
overflow), run `docker compose port` inside an `if` (it exits 1 when `web` is down, and
`set -e` would end the script), and silence the probe's stderr (bash prints
`Connection refused` for every free port).

**Later (T8a, spec revision 3):** `bin/et` unsets `COMPOSE_PROJECT_NAME` once, right after its
`cd` to the repo root and before the first compose call. Compose lets that variable override the
file's `name: event-tickets`, so a value left exported from another project sent every
subcommand to that project: `up` created `et-smoke-other-*` containers and an empty
`et-smoke-other_bundle` volume (which then failed the `css` mount), and `rails runner` found no
database. Easy to break: an `env -u` on each call, or an `unset` only in the `up`/`down`
branches, misses `pick_port`'s `docker compose port` and the `docker compose run` subcommands —
AC-3's project name case runs `up`, a second `up` and `rails runner` to catch that.

**Later (T8b, spec revision 4):** `bin/et up` no longer trusts compose's `--wait` alone. When
compose returns 0, it reads `docker compose ps --format '{{.Health}}'` for `web`, then `css`, and
the first one that is not exactly `healthy` gets `<service> is not healthy (bin/et logs
<service>)` on stderr, exit 1 and no URL; the stack stays up for `bin/et logs`. Why: Compose
v5.0.2 sometimes exited 0 when `--wait-timeout` expired (see the tool-output lesson), and it
counts a service without a healthcheck as ready. `up`'s args are now documented as compose
flags (`up [flags]`); service names and flags that start or wait for nothing are not supported.
Easy to break: use plain `ps`, never `ps -a` (it also lists one-off `web` containers from
`bin/et rails/console/check`, which inherit the healthcheck and stay `starting`); put the call
inside `|| h=""` so a failing `ps` reaches the message instead of ending the script under
`set -e`; compare for equality with `healthy` (a substring match also accepts `unhealthy`).

**Later (`/et-review`, finding 7):** `bin/et help` and `CLAUDE.md` said `RAILS_ENV` and `CI`
are forwarded from the host. That holds only for one-off commands (`docker compose run -e …`):
`up` starts the compose services, whose environment does not read either variable, so `web`
and `css` always run development. The wording now says "to one-off commands (not to `up`'s
services)". Forwarding into `up` was not added — nothing needs a non-development server yet.
