# Event Tickets — project overview

Source of truth for *what* we build. Translated from the original planning doc
(claude.ai, 2026-11-27). The roadmap and statuses live in [roadmap.md](roadmap.md).

## Overview

Event Tickets is a Rails 8 app for selling event tickets: an organizer creates an event with a
seat limit, an attendee buys a ticket and receives a PDF with a QR code, a checker scans it at
the entrance.

It is a GitHub portfolio project. The domain needs no explanation, and under the hood there are
problems worth discussing in an interview: two buyers racing for the last ticket, seat holds
with a timeout, one-time QR validation, background jobs.

Repo name: `event-tickets`. Code, commits and README are in English.

## Roles and scenarios

Three roles, authorization via Pundit.

| Role | Does | Key scenario |
|---|---|---|
| Organizer | Creates events, ticket types and prices, watches sales, assigns checkers | Create a 300-seat concert with Standard and VIP, publish it, watch sales live |
| Attendee | Browses events, buys tickets, downloads the PDF, refunds a ticket | Pick 2 tickets, pay within the 15-minute hold, get an email with the PDF |
| Checker | Scans QR codes at the entrance from a phone | Scan a ticket: green screen = enter, red = already used or forged |

## Features

MVP is the full cycle from creating an event to entering by QR. Payment in the MVP is fake
(a "Pay" button behind an adapter); a real provider comes later.

### MVP

- [ ] Sign-up and sign-in (Rails 8 authentication generator), roles organizer / attendee / checker
- [ ] Event CRUD: title, description, venue, date, cover (Active Storage), status draft / published / cancelled
- [ ] Ticket types with price and seat limit
- [ ] Event catalog: search, filter by date and city, pagination (Pagy)
- [ ] Cart and 15-minute seat hold, automatic release
- [ ] Fake payment through a `PaymentGateway` interface
- [ ] Ticket generation: unique code, QR, PDF, email
- [ ] Scanner page for checkers (phone camera), one-time check-in
- [ ] Organizer dashboard: sold / available / checked in, live via Turbo Streams
- [ ] Demo seed data and demo accounts for each role in the README

### After MVP

- Real payment: Stripe test mode or LiqPay sandbox, webhooks
- Refunds up to N hours before the event
- Promo codes and early-bird prices
- Seating chart with seat selection
- Waitlist: email when a ticket is returned
- JSON API `/api/v1` documented with rswag
- Offline scanner mode (PWA) with sync

## Tech stack

As much built-in Rails 8 as possible, to show the modern approach without extra dependencies.

| Layer | What | Why |
|---|---|---|
| Language and framework | Ruby 4.0, Rails 8.1 | Current versions |
| Database | PostgreSQL 17 | Row locks, check constraints, unique indexes |
| Frontend | Hotwire (Turbo + Stimulus), Tailwind, Importmap | Interactivity without an SPA |
| Auth | Rails authentication generator + Pundit | Sign-in and role permissions |
| Background jobs | Solid Queue | Releasing holds, PDFs, emails |
| Cache and real-time | Solid Cache, Solid Cable | Live sales dashboard |
| Tickets | `rqrcode`, Prawn | QR code and PDF |
| Scanner | Stimulus + `html5-qrcode` | Camera in the phone browser |
| Tests | RSpec, FactoryBot, Capybara, SimpleCov | Models, services, system tests |
| Quality | RuboCop (rails-omakase), Brakeman, bundler-audit | Style and security |
| Infrastructure | Docker Compose, GitHub Actions, Kamal or Render | Local run, CI, demo |

## Data model

Seven tables. Holds and sales are counters on `ticket_types`; every sold ticket is its own row
in `tickets` with its own token.

```mermaid
erDiagram
    users ||--o{ events : "organizes"
    users ||--o{ orders : "places"
    users ||--o{ event_checkers : "scans for"
    events ||--o{ event_checkers : "has"
    events ||--o{ ticket_types : "has"
    orders ||--o{ order_items : "has"
    ticket_types ||--o{ order_items : "sold as"
    order_items ||--o{ tickets : "issues"

    users {
        string email
        string password_digest
        enum role "organizer | attendee | checker"
    }
    events {
        bigint organizer_id FK
        string title
        string venue
        string city
        datetime starts_at
        enum status "draft | published | cancelled"
    }
    event_checkers {
        bigint event_id FK
        bigint user_id FK
    }
    ticket_types {
        bigint event_id FK
        string name
        integer price_cents
        integer capacity
        integer reserved
        integer sold
    }
    orders {
        bigint user_id FK
        enum status "pending | paid | expired | refunded"
        datetime expires_at
        integer total_cents
    }
    order_items {
        bigint order_id FK
        bigint ticket_type_id FK
        integer quantity
        integer price_cents
    }
    tickets {
        bigint order_item_id FK
        string token UK
        datetime checked_in_at
    }
```

`ticket_types` carries `CHECK (sold + reserved <= capacity)` — it is the row that gets locked
when selling. An order for 2 VIP tickets = one `order_items` row with `quantity: 2` and two
`tickets` rows, created after payment.

## Key technical challenges

The interview headline: no ticket is sold twice and no QR passes twice. The database enforces
both guarantees, not Ruby code.

### 1. Concurrent sale of the last ticket

Two buyers press "Buy" on the last seat at the same time. A naive `if available > 0` check lets
both through.

- `TicketType#with_lock` (`SELECT … FOR UPDATE`) in a transaction: the second request waits
  until the first commits its hold
- Lock-free alternative: atomic
  `UPDATE ticket_types SET reserved = reserved + n WHERE reserved + sold + n <= capacity`,
  then check the affected row count
- Safety net: `CHECK (sold + reserved <= capacity)` in Postgres
- Test: 20 threads buy the last 10 tickets, exactly 10 succeed. Worth showcasing in the README

### 2. Hold with a timeout

An order moves `pending → paid` or `pending → expired`, later `paid → refunded`. On creation it
gets `expires_at = 15.minutes.from_now` and a job `ExpireOrderJob.set(wait_until: expires_at)`.
The job is idempotent: if the order is already paid it does nothing. Payment after
`expires_at` is rejected.

### 3. QR code and check-in

- The QR holds a signed token (`signed_id` or `MessageVerifier`), not an id, so a forgery is
  detected immediately
- Check-in is one query:
  `UPDATE tickets SET checked_in_at = now() WHERE id = ? AND checked_in_at IS NULL`.
  0 affected rows = already used; two checkers at different gates cannot both admit one ticket
- A checker sees only the events they are assigned to (Pundit scope)

### 4. PDFs and emails

The PDF is generated later in `GenerateTicketPdfJob` and stored in Active Storage. The email
with the attachment goes out after generation; in dev via `letter_opener`. Payment does not wait
for the PDF: the buyer gets an instant response.

### 5. Money

Prices in cents (`price_cents: integer`) + currency. The price is copied into `order_items` at
purchase time, so an organizer changing the price does not rewrite old orders.

## Quality and deploy

Goal: green CI on every PR, coverage ≥ 90%, and a live demo link in the README.

- **Tests:** models and validations; services (`ReserveTickets`, `PayOrder`, `CheckInTicket`);
  Pundit policies; jobs; Capybara system tests for purchase and check-in; a separate
  concurrency test with threads
- **CI (GitHub Actions):** `bin/et check` in Docker, the same command as locally — RuboCop →
  Brakeman → bundler-audit → RSpec with SimpleCov's 90% gate; the coverage report goes to
  Codecov
- **Local run:** `bin/et setup` installs gems and creates the databases, `bin/et up` starts
  Postgres, the app and the CSS watcher (seeds come with step 2)
- **Deploy:** Render (simpler) or Kamal on a VPS (the Rails 8 way); auto-deploy from `main`
- **README:** GIF of purchase and scanning, demo accounts, DB diagram, a "Design decisions"
  section on locking and tokens, CI and coverage badges
- **Process:** branches and PRs, Conventional Commits, GitHub Issues as the backlog
