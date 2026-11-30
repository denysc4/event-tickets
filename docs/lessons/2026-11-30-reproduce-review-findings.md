# A review finding counts only once it reproduces

**Context:** `/et-review 01-skeleton`.

**What happened:** the fresh-context `/code-review` reported one `important` finding: the `css`
healthcheck (`test -s app/assets/builds/tailwind.css`) would pass on a file left on the bind
mount by an earlier `up`, so a broken Tailwind build would still look healthy. Its failure
scenario assumed the `tailwindcss:watch[always]` watcher keeps running after a failed first
build. Running the scenario took two minutes: on tailwindcss v4.3.4 the watcher exits on a bad
`@import` and on an unknown `@apply` class, and `bin/et up` exits 1 with
`container event-tickets-css-1 exited (0)`. The finding was a false positive. The plausible fix
(delete the file before the watcher starts) would have been a change with nothing behind it.
The opposite happened too: web-console's "never renders behind Docker" was a `nit`, and the
log line `Cannot render console from 172.25.0.1!` confirmed it at once.

**Why:** the reviewer reads code, not running behaviour. Severity tells you how bad a finding
would be, not whether it is true. `/et-review` said "fix each confirmed finding" and never
defined "confirmed", so a confident finding could pass as confirmed without being run. This is
the review-side version of
[verify a tool's output before writing checks against it](2026-11-29-verify-tool-output-assumptions.md).

**Change:** `/et-review` step 2 defines "confirmed": the failure scenario was reproduced, or,
when that is impractical (production, another OS, a later feature), the claim was checked
against the installed gem's or tool's source. A finding that does not reproduce is rejected in
`review.md` with the command that was run and what it showed. Commit:
`chore(pipeline): lessons from the 01-skeleton review`.
