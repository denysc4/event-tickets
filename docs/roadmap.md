# Roadmap

Seven steps; each ends in a working state and a merged PR. Every step runs the pipeline
([pipeline.md](pipeline.md)) as one feature folder `docs/features/NN-<slug>/`.
After step 7 — the "After MVP" items in [project.md](project.md), starting with real payment.

Statuses: `todo` · `spec` · `critique` · `tests` · `code` · `review` · `done`.
Each `/et-*` stage updates the row of its feature.

| # | Step | Feature folder | Status | Scope |
|---|---|---|---|---|
| 1 | Skeleton | `01-skeleton` | critique | `rails new` with Postgres and Tailwind, Docker Compose, `bin/et`, RSpec, RuboCop, GitHub Actions, empty README with badges. Light pipeline mode: smoke checks instead of feature tests |
| 2 | Users and roles | `02-users-roles` | todo | Authentication, Pundit, seed accounts |
| 3 | Events | `03-events` | todo | Event and ticket type CRUD, catalog with search |
| 4 | Purchase | `04-purchase` | todo | Hold with locking, fake payment, `ExpireOrderJob`, concurrency test |
| 5 | Tickets | `05-tickets` | todo | Token, QR, PDF, email |
| 6 | Check-in | `06-check-in` | todo | Scanner page, atomic check-in, organizer dashboard on Turbo Streams |
| 7 | Release | `07-release` | todo | Deploy, GIF and screenshots, "Design decisions" in README, pin repo on profile |
