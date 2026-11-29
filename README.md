# Event Tickets

[![CI](https://github.com/denysc4/event-tickets/actions/workflows/ci.yml/badge.svg)](https://github.com/denysc4/event-tickets/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/denysc4/event-tickets/graph/badge.svg)](https://codecov.io/gh/denysc4/event-tickets)

A Rails 8 app for selling event tickets. An organizer creates an event with a seat limit, an
attendee buys a ticket and gets a PDF with a QR code, and a checker scans it at the door. The
domain is familiar; the interesting parts are under the hood: two buyers racing for the last
seat (the database, not Ruby, decides who gets it), seat holds that expire, QR codes that carry
only a signed token and work once, and background jobs that are safe to run twice.

Work in progress — built step by step, see the [roadmap](docs/roadmap.md).

## Quickstart

Requirement: [Docker](https://docs.docker.com/get-docker/). No Ruby on the host — everything
runs in containers through `bin/et`.

```sh
bin/et setup   # build the dev image, install gems, create the databases
bin/et up      # start Postgres, the app and the CSS watcher; prints the app URL
```

Open the URL `bin/et up` prints — `http://127.0.0.1:3000` unless that port is taken (then it
picks the next free one up to 3009; `ET_PORT=<port> bin/et up` chooses one). `bin/et check` runs
the same checks as CI (RuboCop, Brakeman, bundler-audit, RSpec with a 90% coverage gate);
`bin/et help` lists every command.

## Docs

- [What we build](docs/project.md) and [where we are](docs/roadmap.md)
- [How we work](docs/pipeline.md): every feature goes spec → critique → tests → code → review,
  with the artifacts in [docs/features/](docs/features/)
- [Architecture decisions](docs/adr/README.md) and [lessons learned](docs/lessons/README.md)
