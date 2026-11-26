# Event Tickets

Rails 8 app for selling event tickets: organizers create events with seat limits, attendees buy
tickets and get a PDF with a QR code, checkers scan it at the door. A portfolio project — the
code, the commit history and the design decisions are all meant to be read by others.

- What we build: [docs/project.md](docs/project.md) · Where we are: [docs/roadmap.md](docs/roadmap.md)
- How we work: [docs/pipeline.md](docs/pipeline.md) · Why rules exist: [docs/lessons/](docs/lessons/README.md)
- Decisions: [docs/adr/](docs/adr/README.md) · Later: [docs/backlog.md](docs/backlog.md)

Code, comments, commits, docs and README are in English.

## Invariants

These hold in every change. A spec that touches one must say how it keeps it.

- **No check-then-write for seats or check-ins.** Never `if available > 0` then write. Use
  `with_lock` or an atomic `UPDATE … WHERE <condition>` and check the affected rows, backed by a
  DB constraint (`CHECK (sold + reserved <= capacity)`, unique indexes). *Why: two requests race
  between the check and the write; only the database can serialize them.*
- **Money is integer cents + currency** (`*_cents: integer`), never floats or decimals in Ruby.
  The price is copied into `order_items` at purchase. *Why: float rounding, and an organizer's
  price change must not rewrite past orders.*
- **QR codes carry only a signed token** (`signed_id` / `MessageVerifier`), never a raw id.
  *Why: raw ids are guessable; a signature makes forgeries fail fast.*
- **Jobs are idempotent.** Running a job twice, or after the state moved on (an already-paid order
  in `ExpireOrderJob`), is a no-op. *Why: Solid Queue retries, and timeouts race with payments.*

## Commands

Everything runs in Docker through `bin/et`. **Never run `ruby`, `bundle`, `rails` or `rspec` on
the host** — the host has macOS system Ruby 2.6, which breaks silently or installs wrong gems.
When you need an operation `bin/et` lacks, add a subcommand to it instead of typing a raw
`docker compose …` command.

<!-- Filled in roadmap step 1 (skeleton), when bin/et and docker-compose.yml exist. -->
_Not available yet — created in roadmap step 1._ Planned: `bin/et up | down | setup | rails … |
rspec … | rubocop … | brakeman | console | bash | check` (`check` = rubocop → brakeman →
bundler-audit → full rspec, stops at the first failure).

## Workflow

Every task goes through the pipeline in [docs/pipeline.md](docs/pipeline.md):
`/et-spec` → `/et-critique` (**user approves the spec**) → `/et-tests` → `/et-code` →
`/et-review` (**user approves the PR**). Each stage ends with a handoff block naming the next
command.

Short path, only for docs, config, or < ~10 lines with no logic outside `app/`, `db/`, `spec/`:
change → `bin/et check` → commit.

## Verification

Do not say "done" without evidence:

- after any code change: `bin/et rubocop` on the changed files and `bin/et rspec` for the
  related specs;
- before a PR: `bin/et check` (full suite + brakeman + bundler-audit);
- UI changes: a system spec covering the changed flow.

If a check fails, say so with the output. Never weaken a test or a constraint to get green.

## Git

- Branch per feature: `feat/NN-<slug>` (also `fix/…`, `chore/…`). Conventional Commits.
- Claude creates branches, commits and opens PRs with `gh`. **Never push to `main`, never merge.**
- Each pipeline stage commits its own artifact (see pipeline.md).

## Lessons

When the pipeline changes, a stage fails, a critic misses something, or the user corrects you —
write a lesson in `docs/lessons/` ([format](docs/lessons/README.md)). Turn a lesson into a rule
here or in the relevant skill; the lesson keeps the story. Changes to the pipeline itself
(skills, agents, `docs/pipeline.md`, this file, `bin/et`): propose first, apply after the user's
ok, commit together with the lesson.
