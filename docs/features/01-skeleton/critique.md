# Critique — 01-skeleton

**Status:** approved (2026-11-29)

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

## Conflicts for the user
- _none_ — the critics did not contradict each other.

## Open questions for the user
- **Accepted non-determinism in `check`:** `brakeman --ensure-latest` and `bundler-audit
  --update` can fail a PR with no code change (and need network). Recommendation: keep — that is
  what a security gate is for; Dependabot bumps the gems.
- **Red proof on a throwaway draft PR** (`chore/ci-red-proof`, closed after it goes red) instead
  of a commit + revert in the feature PR. Recommendation: throwaway PR — keeps the portfolio PR
  history clean.
- **Codecov via OIDC** with a `CODECOV_TOKEN` fallback that only you can add (repo secret).
  Recommendation: try OIDC first.

## Decisions (2026-11-29)
User replied `ok`: the spec is approved and all three recommendations above are taken — keep the
security-gate non-determinism, red proof on a throwaway draft PR, Codecov via OIDC first.
