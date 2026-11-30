# A spec assumed a tool's output format and nothing checked it before code

**Context:** `/et-code 01-skeleton`, task T4 (light mode).

**What happened:** the Approach said SimpleCov writes absolute container paths
(`/rails/app/…`) into `coverage/coverage.json`, so `codecov.yml` needed `fixes: ["/rails/::"]`,
and the AC-4 / AC-6 smoke checks were written against that. The installed simplecov 1.3.2 writes
repo-relative paths (`app/…`, root in `meta.root`). `bin/et check` was green, but the AC-4 check
was red for a reason that was not a bug, and the `codecov.yml` rule would have mapped nothing.
`/et-code` stopped, and the spec went back to `/et-spec`.

**Why:** the behaviour came from memory of an older simplecov (0.22 + `simplecov_json_formatter`).
Neither critic could catch it: both read only the spec. In light mode the red proof cannot run
against the real tool either, because nothing is installed yet. The spec already did the right
thing once — "in T2, check that `gem env home` … points to `/usr/local/bundle`" — but did not do
it for SimpleCov.

**Second occurrence** (`/et-tests 01-skeleton`, revision 2): AC-3 says "`up` prints nothing on
stderr (no probe noise)". `docker compose up -d --wait` writes its progress
(` Container event-tickets-db-1 Healthy`) to stderr, which a one-line run showed. Both critics
passed the AC over two rounds. The smoke check tests what the parenthesis means instead: every
stderr line of `up` is a compose progress line. Found only because the test stage ran the tool
before writing the check.

**Third occurrence** (`/et-tests 01-skeleton`, revision 3): the spec trusted
`docker compose up -d --wait --wait-timeout 120` to exit non-zero when a service is still not
healthy at the timeout. AC-3's unhealthy case saw Compose v5.0.2 exit **0** after 123 s, with no
timeout line, in about 2 of 7 runs; `bin/et up` then printed the URL for a stack whose `css` was
never healthy. Compose also counts a service without a healthcheck as ready. Fixed in spec
revision 4 (T8b): `bin/et up` checks `web` and `css` health itself after compose returns 0. The
red checks for it do not rest on the intermittent timeout; they reach "compose returned 0 but a
service is not healthy" every time (no healthcheck, a 300 s start period with `--wait=false`, an
always-failing probe).

**Change:** `/et-spec`'s checklist has a new line: every claim about a third-party tool's
output, exit code or default that an AC or a config relies on is either checked against the
installed version (command and result in the Approach), or a task says "verify in T<n>" before
tests are written against it. Approved at the 01-skeleton review, 2026-11-30; same commit as
this paragraph (`chore(pipeline): lessons from the 01-skeleton review`).
