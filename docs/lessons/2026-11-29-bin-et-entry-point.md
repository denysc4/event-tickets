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
