# 0001. Develop and run CI inside Docker through `bin/et`

**Status:** accepted
**Date:** 2026-11-28
**Feature:** docs/features/01-skeleton

## Context

The host is macOS with system Ruby 2.6; installing Ruby 4.0 natively drifts between machines and
breaks silently. CI should run exactly what a developer runs, so a green `bin/et check` locally
means a green PR. Claude runs commands on the developer's behalf and needs one predictable
entry point instead of remembering `docker compose …` flags.

## Decision

- All Ruby runs in a dev image (`Dockerfile.dev`, `ruby:4.0-slim`) orchestrated by
  `docker-compose.yml` (`db` = Postgres 17, `web`, `css`). The production `Dockerfile` from
  `rails new` stays untouched for deploy (step 7).
- `bin/et` (bash) is the only interface: `setup`, `up`, `check`, `rspec`, … Each subcommand is a
  thin wrapper over `docker compose run --rm` / `up` / `down`.
- Gems are installed in the image at build time **and** mounted at `/usr/local/bundle` from a
  named volume. Docker seeds an empty named volume from the image, so a fresh machine or CI
  runner starts with all gems; locally `bin/et bundle install` updates the volume without a
  rebuild.
- `bin/et setup` does not build; `docker compose run` builds the image only if it is missing.
  `bin/et build` rebuilds explicitly. This lets CI build the image with a layer cache first and
  have `setup` reuse it.
- CI (GitHub Actions) runs `bin/et setup` and `bin/et check` — the same commands as locally.
- The DB connection comes from `DB_HOST` / `DB_USER` / `DB_PASSWORD` in `config/database.yml`,
  not `DATABASE_URL`, because `DATABASE_URL` would also override the test database name.

## Alternatives

- Native Ruby on the host (rbenv/mise) — fastest feedback, but every machine differs and the
  host's system Ruby keeps getting in the way.
- Native CI (`ruby/setup-ruby` + Postgres service container, the Rails-generated `ci.yml`) —
  faster CI with built-in gem cache, but CI and local would run different commands; chosen
  against by the user for parity.
- Dev Containers (`rails new --devcontainer`) — ties the workflow to an editor; `bin/et` works
  from any terminal and from Claude.

## Consequences

- Easier: one command set for humans, Claude and CI; Postgres 17 everywhere.
- Harder: ~1–2 s container start per command; `Dockerfile.dev` changes need `bin/et build`;
  CI needs a Docker layer cache to stay fast.
- One checkout per machine: the compose project name `event-tickets` is fixed, so every
  checkout and worktree shares the same containers and volumes (`bin/et down -v` in one wipes
  the databases of all). A per-checkout name is in [the backlog](../backlog.md).
- Must test: `bin/et setup` on a clean state, `bin/et check` exit codes (fail-fast), and that
  CI's result equals `bin/et check`'s exit code.
