#!/usr/bin/env bash
# Smoke checks for roadmap step 1 (docs/features/01-skeleton, light mode — see docs/pipeline.md).
# Runs every acceptance criterion from the host shell. Plain bash 3.2 (macOS /bin/bash).
#
#   spec/smoke/skeleton.sh             AC-2 AC-4 AC-5 AC-6 AC-7 AC-8 (non-destructive)
#   spec/smoke/skeleton.sh AC-2 AC-8   only these
#   spec/smoke/skeleton.sh AC-1 AC-3   DESTRUCTIVE: resets to the spec's "fresh state" first —
#                                      `docker compose down -v` deletes the event-tickets
#                                      containers and volumes (dev and test databases),
#                                      `docker rmi event-tickets-dev` the dev image (postgres:17
#                                      stays), then runs the checks in a fresh `git clone` of HEAD
#   spec/smoke/skeleton.sh all         every AC
#
# AC-3 holds ports 3000-3009 with background `nc -lk` (macOS BSD nc) and kills them on exit.
# AC-3 also starts the stack once with COMPOSE_PROJECT_NAME=et-smoke-other exported and removes
# that made-up project's containers and volumes afterwards (and on exit).
# AC-5 temporarily edits two files in the working copy and restores them on exit.
# AC-6 and AC-7 need network, `gh`, the pushed PR and the closed red-proof PR (task T6).
# Exit status: 0 when every check passes, 1 otherwise. Logs stay in $WORK on failure.

set -uo pipefail
# COMPOSE_PROJECT_NAME overrides the file's `name:`: a value exported for another project would
# point the raw `docker compose down -v` of the fresh state at that project's volumes.
unset CI RAILS_ENV ET_PORT COMPOSE_FILE COMPOSE_PROJECT_NAME

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT" || exit 1

REPO=denysc4/event-tickets
FEATURE_BRANCH=feat/01-skeleton
RED_BRANCH=chore/ci-red-proof
PROJECT=event-tickets
# A made-up compose project name for the AC-3 project name case; nothing else uses it.
OTHER_PROJECT=et-smoke-other
IMAGE=event-tickets-dev
SUBCOMMANDS="help build setup up down logs rails rspec rubocop brakeman console bash bundle check"
CI_BADGE="https://github.com/$REPO/actions/workflows/ci.yml/badge.svg"
CODECOV_BADGE="https://codecov.io/gh/$REPO/graph/badge.svg"
# Prints "<Rails.env> <database> <server_version>", so a check sees which DB answered.
DB_RUNNER='c = ActiveRecord::Base.connection; puts [Rails.env, c.current_database, c.select_value("SHOW server_version")].join(" ")'

WORK=$(mktemp -d "${TMPDIR:-/tmp}/et-smoke.XXXXXX")
CHECKS=0
FAILED=0
FAILURES=""
MANUAL=""
AC=""
RC=0
RESTORE=""
NC_PIDS=""
CLONE=""
FRESH=""
SETUP_DONE=""
OTHER_USED=""
ONEOFF_PID=""

# --- reporting ---------------------------------------------------------------------------------

start() { AC=$1; printf '\n== %s — %s\n' "$1" "$2"; }
pass() { CHECKS=$((CHECKS + 1)); printf '  ok      %s\n' "$1"; }
fail() {
  CHECKS=$((CHECKS + 1)); FAILED=$((FAILED + 1))
  printf '  FAIL    %s\n' "$1"
  FAILURES="$FAILURES
  $AC: $1"
}
manual() { printf '  MANUAL  %s\n' "$1"; MANUAL="$MANUAL
  $AC: $1"; }

# check "description" command [args…] — passes when the command succeeds
check() { local desc=$1; shift; if "$@"; then pass "$desc"; else fail "$desc"; return 1; fi; }

# --- running commands --------------------------------------------------------------------------

# run NAME cmd… — stdout → $WORK/NAME.out, stderr → $WORK/NAME.err, exit code → RC
run() { local name=$1; shift; "$@" </dev/null >"$WORK/$name.out" 2>"$WORK/$name.err"; RC=$?; }
# runc NAME cmd… — stdout and stderr together → $WORK/NAME.log, exit code → RC
runc() { local name=$1; shift; "$@" </dev/null >"$WORK/$name.log" 2>&1; RC=$?; }

rc_is() { [ "$RC" -eq "$1" ]; }
installed() { command -v "$1" >/dev/null; }
rc_nonzero() { [ "$RC" -ne 0 ]; }
has() { grep -q -- "$2" "$1"; }
has_fixed() { grep -qF -- "$2" "$1"; }
lacks() { ! grep -q -- "$2" "$1"; }
lacks_fixed() { ! grep -qF -- "$2" "$1"; }
empty() { [ ! -s "$1" ]; }
same_file() { diff -q "$1" "$2" >/dev/null; }
absent() { local f; for f in "$@"; do [ ! -e "$f" ] || return 1; done; }

# in_order FILE pattern… — each fixed string occurs, on a later line than the previous one
in_order() {
  local file=$1 last=0 line pat; shift
  for pat in "$@"; do
    line=$(grep -nF -- "$pat" "$file" | head -1 | cut -d: -f1)
    [ -n "$line" ] && [ "$line" -gt "$last" ] || return 1
    last=$line
  done
}

need_bin_et() {
  if [ -x bin/et ]; then return 0; fi
  fail "bin/et exists and is executable (in $(pwd))"
  return 1
}

# Subcommand names in a usage text: lines "  <name> [args]  <description>" (two-space indent,
# then a name, then at least one more word).
usage_names() { sed -n 's/^  \([a-z][a-z-]*\)[[:space:]][[:space:]]*[^[:space:]].*/\1/p' "$1" | sort -u; }
expected_names() { printf '%s\n' $SUBCOMMANDS | sort -u; }
same_names() { diff <(usage_names "$1") <(expected_names) >"$WORK/names.diff"; }

# --- temporary edits (AC-5) --------------------------------------------------------------------

bak_path() { printf '%s/bak.%s' "$WORK" "$(printf '%s' "$1" | tr / _)"; }
backup() { cp -p "$1" "$(bak_path "$1")" && RESTORE="$RESTORE $1"; }
restore_all() {
  local f
  for f in $RESTORE; do cp -p "$(bak_path "$f")" "$f"; done
  RESTORE=""
}

# inject_after FILE PATTERN TEXT — insert TEXT (may contain \n) after the first line matching PATTERN
inject_after() {
  local file=$1 pattern=$2 text=$3
  awk -v pat="$pattern" -v text="$text" '
    { print }
    !done && index($0, pat) { n = split(text, lines, "\\n"); for (i = 1; i <= n; i++) print lines[i]; done = 1 }
  ' "$file" >"$WORK/inject.tmp" && cat "$WORK/inject.tmp" >"$file"
}

cleanup() {
  restore_all
  release_ports
  if [ -n "$CLONE" ] && [ -x "$CLONE/bin/et" ]; then (cd "$CLONE" && bin/et down) >/dev/null 2>&1; fi
  if [ -n "$OTHER_USED" ]; then remove_other_project; fi
  stop_oneoffs
  if [ "$FAILED" -eq 0 ]; then rm -rf "$WORK"; fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# --- docker helpers (AC-1, AC-3) ---------------------------------------------------------------

project_containers() { docker ps -q --filter "label=com.docker.compose.project=$PROJECT" "$@"; }
healthy() { [ -n "$(project_containers --filter "label=com.docker.compose.service=$1" --filter health=healthy)" ]; }
# Not project_containers: `docker ps -q` ignores --format and prints ids.
ports_of() { docker ps --filter "label=com.docker.compose.project=$PROJECT" --filter "label=com.docker.compose.service=$1" --format '{{.Ports}}'; }
# web_on_loopback_only PORT — web publishes 127.0.0.1:PORT->3000 and nothing on 0.0.0.0 / [::]
web_on_loopback_only() {
  local ports; ports=$(ports_of web)
  printf '%s' "$ports" | grep -qF "127.0.0.1:$1->3000/tcp" && ! printf '%s' "$ports" | grep -qE "(0\.0\.0\.0|\[::\]):"
}
db_unpublished() { local ports; ports=$(ports_of db); [ -n "$(project_containers --filter label=com.docker.compose.service=db)" ] && ! printf '%s' "$ports" | grep -qF -- "->"; }
nothing_running() { [ -z "$(project_containers)" ]; }
image_exists() { docker image inspect "$IMAGE" >/dev/null 2>&1; }
image_missing() { ! image_exists; }
# up_returns_200 PORT / up_unreachable PORT — GET http://127.0.0.1:PORT/up
up_returns_200() { [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://127.0.0.1:$1/up")" = 200 ]; }
up_unreachable() { ! curl -fsS -o /dev/null --max-time 5 "http://127.0.0.1:$1/up" 2>/dev/null; }
# db_answers LOG ENV — the runner line says ENV, event_tickets_ENV, PostgreSQL 17.x
db_answers() { grep -qE "^$2 event_tickets_$2 17\.[0-9]" "$1"; }

# --- ports (AC-3) ------------------------------------------------------------------------------
# Computed with `nc -z`, independently of bin/et's own probe (spec AC-3), so a bug in the probe
# cannot hide behind the same bug here.

listening() { nc -z 127.0.0.1 "$1" >/dev/null 2>&1; }
# lowest_free — the lowest port in 3000-3009 on which nothing accepts a connection, or nothing
lowest_free() { local p; for p in 3000 3001 3002 3003 3004 3005 3006 3007 3008 3009; do listening "$p" || { echo "$p"; return 0; }; done; return 1; }
# free_port_other_than P — the first port in 3001-3009, not P, on which nothing listens
free_port_other_than() { local q; for q in 3001 3002 3003 3004 3005 3006 3007 3008 3009; do [ "$q" = "$1" ] || listening "$q" || { echo "$q"; return 0; }; done; return 1; }
# hold PORT — listen on 127.0.0.1:PORT in the background until release_ports. -k: a plain
# `nc -l` exits after the first connection, which bin/et's probe makes.
hold() {
  local i
  local pid
  nc -lk 127.0.0.1 "$1" </dev/null >/dev/null 2>&1 &
  pid=$!
  NC_PIDS="$NC_PIDS $pid"
  # Our nc must be alive too: something else listening (a Docker forward that lingers after
  # `down`) would satisfy `listening` alone.
  for i in 1 2 3 4 5 6 7 8 9 10; do listening "$1" && kill -0 "$pid" 2>/dev/null && return 0; sleep 0.2; done
  return 1
}
# hold_all_free — hold every free port in 3000-3009 (ports other programs use count as held)
hold_all_free() { local p; for p in 3000 3001 3002 3003 3004 3005 3006 3007 3008 3009; do listening "$p" || hold "$p" || return 1; done; }
release_ports() {
  local pid
  for pid in $NC_PIDS; do kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; done
  NC_PIDS=""
}
# printed_port NAME — the port in the last stdout line `App: http://127.0.0.1:<port>` of run NAME
printed_port() { tail -n 1 "$WORK/$1.out" | sed -n 's|^App: http://127\.0\.0\.1:\([0-9][0-9]*\)$|\1|p'; }
last_line_is_app_url() { [ "$(tail -n 1 "$WORK/$1.out")" = "App: http://127.0.0.1:$2" ]; }
# no_probe_noise NAME — every stderr line of run NAME is a compose progress line. Compose writes
# its progress (" Container event-tickets-web-1 Healthy") to stderr, so "nothing on stderr" can
# only mean nothing from bin/et itself: no `Connection refused`, no /dev/tcp, no bash error.
no_probe_noise() { ! grep -vE '^[[:space:]]*(Container|Network|Volume|Image)[[:space:]]' "$WORK/$1.err" | grep -q .; }
# down_clean NAME — `bin/et down`, then nothing of this project runs (each port case starts so)
down_clean() { runc "$1" bin/et down; nothing_running; }

# Spec: "fresh state" = `docker compose down -v` in the working copy, then `docker rmi
# event-tickets-dev` (postgres:17 stays: another local project may use it), then a fresh
# `git clone` of the branch into a temporary directory. Done once per run.
fresh_state() {
  [ -n "$FRESH" ] && return 0
  local saved_ac=$AC
  AC="fresh state"
  printf '\n== fresh state (destructive: containers, volumes and the dev image of %s)\n' "$PROJECT"
  # Guard: without our compose file, `docker compose` would search parent directories and could
  # tear down an unrelated project.
  if ! grep -q "^name: $PROJECT\$" docker-compose.yml 2>/dev/null; then
    fail "docker-compose.yml exists with 'name: $PROJECT'"
    AC=$saved_ac; return 1
  fi
  if [ -n "$(git status --porcelain)" ]; then
    printf '  note    uncommitted changes are not in the clone; it tests HEAD only\n'
  fi
  # Clone before anything destructive, so a failed clone leaves the volumes and the image alone.
  # Check out HEAD's commit, not a branch name: a detached HEAD has none.
  CLONE="$WORK/clone"
  if ! { git clone -q --no-checkout "$ROOT" "$CLONE" &&
         git -C "$CLONE" checkout -q --detach "$(git -C "$ROOT" rev-parse HEAD)"; }; then
    fail "git clone of HEAD into $CLONE"; CLONE=""; AC=$saved_ac; return 1
  fi
  runc fresh-down docker compose -f "$ROOT/docker-compose.yml" down -v
  if ! rc_is 0; then fail "docker compose down -v (log: $WORK/fresh-down.log)"; AC=$saved_ac; return 1; fi
  if image_exists; then
    runc fresh-rmi docker rmi "$IMAGE"
    if ! rc_is 0; then fail "docker rmi $IMAGE (log: $WORK/fresh-rmi.log)"; AC=$saved_ac; return 1; fi
  fi
  pass "fresh state: containers, volumes and $IMAGE removed, clone at $CLONE"
  FRESH=1; AC=$saved_ac
}

# --- acceptance criteria -----------------------------------------------------------------------

ac1() {
  start AC-1 "Setup from a fresh state"
  # Regression guard for the T3a fix: a socket probe can report healthy during the image's
  # socket-only init server, before web can reach db:5432. Too intermittent for setup to show.
  check "db healthcheck probes over TCP (pg_isready -h 127.0.0.1)" \
    grep -qE 'pg_isready.*"-h", *"127\.0\.0\.1"' "$ROOT/docker-compose.yml"
  fresh_state || return
  cd "$CLONE" || return
  need_bin_et || { cd "$ROOT"; return; }
  check "image $IMAGE does not exist before setup" image_missing
  runc setup-1 bin/et setup
  check "bin/et setup exits 0 (log: $WORK/setup-1.log)" rc_is 0
  SETUP_DONE=1
  check "image $IMAGE exists after setup (built in this run)" image_exists
  runc pg-dev bin/et rails runner "$DB_RUNNER"
  check "development DB answers: exit 0 (log: $WORK/pg-dev.log)" rc_is 0
  check "development env reaches event_tickets_development on PostgreSQL 17.x" \
    db_answers "$WORK/pg-dev.log" development
  runc pg-test env RAILS_ENV=test bin/et rails runner "$DB_RUNNER"
  check "test DB exists: RAILS_ENV=test rails runner exits 0 (log: $WORK/pg-test.log)" rc_is 0
  # Fails if bin/et does not forward RAILS_ENV: the runner would answer from the dev DB.
  check "RAILS_ENV=test is forwarded and reaches event_tickets_test on PostgreSQL 17.x" \
    db_answers "$WORK/pg-test.log" test
  runc setup-2 bin/et setup
  check "second bin/et setup exits 0 (idempotent; log: $WORK/setup-2.log)" rc_is 0

  # Approach: setup prepares both DBs with an explicit RAILS_ENV each, so a forwarded
  # RAILS_ENV=test must not leave the development DB unprepared. `db:drop` in development drops
  # both DBs; the dev runner failing afterwards proves the drop worked.
  runc db-drop bin/et rails db:drop
  check "precondition: bin/et rails db:drop exits 0 (log: $WORK/db-drop.log)" rc_is 0
  runc pg-dropped bin/et rails runner "$DB_RUNNER"
  check "precondition: development DB is gone after db:drop (log: $WORK/pg-dropped.log)" rc_nonzero
  runc pg-test-dropped env RAILS_ENV=test bin/et rails runner "$DB_RUNNER"
  check "precondition: test DB is gone after db:drop (log: $WORK/pg-test-dropped.log)" rc_nonzero
  runc setup-test env RAILS_ENV=test bin/et setup
  check "RAILS_ENV=test bin/et setup exits 0 (log: $WORK/setup-test.log)" rc_is 0
  runc pg-dev-2 bin/et rails runner "$DB_RUNNER"
  check "RAILS_ENV=test setup still prepares the development DB (log: $WORK/pg-dev-2.log)" \
    db_answers "$WORK/pg-dev-2.log" development
  runc pg-test-2 env RAILS_ENV=test bin/et rails runner "$DB_RUNNER"
  check "RAILS_ENV=test setup prepares the test DB (log: $WORK/pg-test-2.log)" \
    db_answers "$WORK/pg-test-2.log" test
  cd "$ROOT" || exit 1
}

ac2() {
  start AC-2 "bin/et usage and Docker errors"
  need_bin_et || return
  local stub="$WORK/stub" marker="$WORK/docker-was-called" cmd
  mkdir -p "$stub"
  printf '#!/bin/sh\ntouch "%s"\nexit 1\n' "$marker" >"$stub/docker"
  chmod +x "$stub/docker"

  run help env PATH="$stub:$PATH" bin/et help
  check "help: exit 0" rc_is 0
  check "help: usage on stdout lists exactly: $SUBCOMMANDS (see $WORK/names.diff)" same_names "$WORK/help.out"
  check "help: nothing on stderr" empty "$WORK/help.err"
  # Spec revision 4 (T8b): up takes compose flags only, no service names.
  check "help: up is listed as 'up [flags]'" grep -q '^  up \[flags\] ' "$WORK/help.out"

  run noargs env PATH="$stub:$PATH" bin/et
  check "no arguments: exit 1" rc_is 1
  check "no arguments: usage on stderr" same_names "$WORK/noargs.err"
  check "no arguments: nothing on stdout" empty "$WORK/noargs.out"

  run unknown env PATH="$stub:$PATH" bin/et frobnicate
  check "unknown subcommand: exit 1" rc_is 1
  check "unknown subcommand: usage on stderr" same_names "$WORK/unknown.err"
  check "unknown subcommand: nothing on stdout" empty "$WORK/unknown.out"

  check "help / no arguments / unknown never call docker" absent "$marker"
  # Self-test of the stub: a real subcommand must call it, otherwise the check above proves nothing.
  run stub-self-test env PATH="$stub:$PATH" bin/et rspec
  check "stub self-test: bin/et rspec does call docker" test -e "$marker"

  for cmd in $SUBCOMMANDS; do
    [ "$cmd" = help ] && continue
    run "nodocker-$cmd" env -u DOCKER_CONTEXT DOCKER_HOST=unix:///nonexistent bin/et "$cmd"
    check "Docker unreachable, bin/et $cmd: exit 1" rc_is 1
    check "Docker unreachable, bin/et $cmd: 'Docker is not running' on stderr" \
      has_fixed "$WORK/nodocker-$cmd.err" "Docker is not running"
    check "Docker unreachable, bin/et $cmd: no other output" only_docker_message "$cmd"
  done
}

only_docker_message() {
  empty "$WORK/nodocker-$1.out" && ! grep -vF "Docker is not running" "$WORK/nodocker-$1.err" | grep -q .
}

ac3() {
  start AC-3 "Up / down from a fresh state"
  fresh_state || return
  cd "$CLONE" || return
  need_bin_et || { cd "$ROOT"; return; }
  if [ -z "$SETUP_DONE" ]; then
    runc setup-3 bin/et setup
    check "precondition: bin/et setup exits 0 (log: $WORK/setup-3.log)" rc_is 0
  fi
  local p
  p=$(lowest_free)
  if ! check "precondition: a free port in 3000-3009 (lowest: ${p:-none}; computed with nc -z)" test -n "$p"; then
    cd "$ROOT"; return
  fi
  check "tailwind.css is not built before up (setup does not build CSS)" \
    absent app/assets/builds/tailwind.css

  # Happy path. Separate streams: the App line is the last stdout line, stderr has no probe noise.
  run up bin/et up
  check "bin/et up exits 0 (log: $WORK/up.out, $WORK/up.err)" rc_is 0
  check "web is healthy when up returns" healthy web
  check "css is healthy when up returns" healthy css
  check "last stdout line is 'App: http://127.0.0.1:$p' (got: '$(tail -n 1 "$WORK/up.out")')" \
    last_line_is_app_url up "$p"
  check "stderr has only compose progress, no probe noise (see $WORK/up.err)" no_probe_noise up
  check "GET http://127.0.0.1:$p/up → 200" up_returns_200 "$p"
  check "web publishes only 127.0.0.1:$p (dev error pages stay off the network)" web_on_loopback_only "$p"
  check "db publishes no port to the host" db_unpublished
  check "app/assets/builds/tailwind.css exists and is non-empty (built by the css watcher)" \
    test -s app/assets/builds/tailwind.css

  # A second up while the services run reuses web's port instead of probing past it.
  run up-again bin/et up
  check "second bin/et up exits 0 (log: $WORK/up-again.out, $WORK/up-again.err)" rc_is 0
  check "second bin/et up prints the same port $p (got: '$(tail -n 1 "$WORK/up-again.out")')" \
    last_line_is_app_url up-again "$p"

  # A valid, free ET_PORT is used as is, and wins over reusing web's port (Approach: step 1
  # before step 2). E is never 3000, so a bin/et that ignores ET_PORT cannot pass by accident.
  local e
  e=$(free_port_other_than "$p")
  if check "precondition: a second free port E in 3001-3009 (E: ${e:-none})" test -n "$e"; then
    run up-etport up_with_port "$e"
    check "ET_PORT=$e: bin/et up exits 0 (log: $WORK/up-etport.out, $WORK/up-etport.err)" rc_is 0
    check "ET_PORT=$e: last stdout line is 'App: http://127.0.0.1:$e' (got: '$(tail -n 1 "$WORK/up-etport.out")')" \
      last_line_is_app_url up-etport "$e"
    check "ET_PORT=$e: GET http://127.0.0.1:$e/up → 200" up_returns_200 "$e"
    check "ET_PORT=$e: web publishes only 127.0.0.1:$e" web_on_loopback_only "$e"
  fi

  runc down bin/et down
  check "bin/et down exits 0" rc_is 0
  check "no $PROJECT container is running after down" nothing_running
  check "GET http://127.0.0.1:$p/up fails after down" up_unreachable "$p"

  ac3_port_cases "${e:-}"
  ac3_project_name
  ac3_unhealthy
  ac3_no_healthcheck
  ac3_web_no_healthcheck
  ac3_still_starting
  ac3_now_unhealthy
  ac3_ps_fails
  ac3_oneoff_running
  cd "$ROOT" || exit 1
}

# up_with_port PORT — `bin/et up` with ET_PORT=PORT (a function, so `run` can call it)
up_with_port() { ET_PORT=$1 bin/et up; }

# Each case starts with `bin/et down` (a failed bind leaves db/css running) and nothing of this
# project listening. <P> is recomputed after each down: other projects' containers may come and
# go during the run.
ac3_port_cases() {
  local e=$1 p got v

  # <P> held → up picks a higher port. Skipped at 3009: the all-held case covers it.
  check "<P> held: precondition: down, nothing of $PROJECT running" down_clean down-held
  p=$(lowest_free)
  if [ -n "$p" ] && [ "$p" -lt 3009 ]; then
    if check "<P> held: precondition: nc holds 127.0.0.1:$p" hold "$p"; then
      run up-held bin/et up
      got=$(printed_port up-held)
      check "<P> held: bin/et up exits 0 (log: $WORK/up-held.out, $WORK/up-held.err)" rc_is 0
      check "<P> held: prints a port above $p (got: '${got:-none}')" test -n "$got" -a "${got:-0}" -gt "$p"
      check "<P> held: GET http://127.0.0.1:${got:-?}/up → 200" up_returns_200 "${got:-0}"
    fi
    release_ports
  else
    manual "<P> held case skipped: <P> is ${p:-none} (the all-held case covers 3009)"
  fi

  # ET_PORT=E while E is held → the explicit choice is not second-guessed: compose's bind fails.
  check "ET_PORT held: precondition: down, nothing of $PROJECT running" down_clean down-etport-held
  if check "ET_PORT=${e:-none} held: precondition: nc holds 127.0.0.1:${e:-none}" hold "${e:-0}"; then
    runc up-etport-held up_with_port "$e"
    check "ET_PORT=$e held: bin/et up exits non-zero (log: $WORK/up-etport-held.log)" rc_nonzero
    check "ET_PORT=$e held: output names the failed port bind" \
      grep -qiE "address already in use|port is already allocated" "$WORK/up-etport-held.log"
    # Docker Desktop says "Bind for 0.0.0.0:<port>" even for a 127.0.0.1 publish: match any host.
    check "ET_PORT=$e held: the failed bind is on port $e, the one asked for" \
      grep -qE "[0-9]:$e([^0-9]|\$)" "$WORK/up-etport-held.log"
  fi
  release_ports

  # Invalid ET_PORT → rejected before compose runs.
  for v in abc 0 65536 08; do
    check "ET_PORT=$v: precondition: down, nothing of $PROJECT running" down_clean "down-etport-$v"
    run "up-etport-$v" up_with_port "$v"
    check "ET_PORT=$v: exits 1" rc_is 1
    check "ET_PORT=$v: 'ET_PORT must be a port number (1-65535)' on stderr" \
      has_fixed "$WORK/up-etport-$v.err" "ET_PORT must be a port number (1-65535)"
    check "ET_PORT=$v: no $PROJECT container is started" nothing_running
  done

  # ET_PORT= (empty) acts as unset, as compose's ${ET_PORT:-3000} does.
  check "ET_PORT= (empty): precondition: down, nothing of $PROJECT running" down_clean down-etport-empty
  p=$(lowest_free)
  run up-etport-empty up_with_port ""
  check "ET_PORT= (empty): bin/et up exits 0 (log: $WORK/up-etport-empty.out, .err)" rc_is 0
  check "ET_PORT= (empty): acts as unset, prints 'App: http://127.0.0.1:${p:-none}'" \
    last_line_is_app_url up-etport-empty "${p:-none}"

  # Every port in 3000-3009 held → no free port, nothing started.
  check "all held: precondition: down, nothing of $PROJECT running" down_clean down-all-held
  if check "all held: precondition: every port in 3000-3009 is held" hold_all_free; then
    run up-all-held bin/et up
    check "all held: exits 1" rc_is 1
    check "all held: 'No free port in 3000-3009' on stderr" \
      has_fixed "$WORK/up-all-held.err" "No free port in 3000-3009"
    check "all held: stderr names ET_PORT" has_fixed "$WORK/up-all-held.err" "ET_PORT"
    check "all held: no $PROJECT container is started" nothing_running
  fi
  release_ports
  runc down-ports bin/et down
}

# containers_of PROJECT — ids of a compose project's containers in any state: a bin/et that obeys
# COMPOSE_PROJECT_NAME can leave them `Created` (never running) when its fresh bundle volume fails.
containers_of() { docker ps -aq --filter "label=com.docker.compose.project=$1"; }
other_project_absent() { [ -z "$(containers_of "$OTHER_PROJECT")" ]; }
other_project_gone() {
  other_project_absent && [ -z "$(docker volume ls -q --filter "label=com.docker.compose.project=$OTHER_PROJECT")" ]
}
# all_services_running — db, web and css each have a running container under $PROJECT
all_services_running() {
  local s
  for s in db web css; do [ -n "$(project_containers --filter "label=com.docker.compose.service=$s")" ] || return 1; done
}
up_other_project() { COMPOSE_PROJECT_NAME=$OTHER_PROJECT bin/et up; }
runner_other_project() { COMPOSE_PROJECT_NAME=$OTHER_PROJECT bin/et rails runner "$DB_RUNNER"; }
down_other_project() { COMPOSE_PROJECT_NAME=$OTHER_PROJECT bin/et down; }
# Removes whatever a bin/et that obeys COMPOSE_PROJECT_NAME left under the made-up name
# (containers, network, its own pgdata/bundle volumes). The shared event-tickets-dev image stays.
# -p names the made-up project explicitly; the script itself runs with COMPOSE_PROJECT_NAME unset.
remove_other_project() {
  [ -n "$CLONE" ] || return 0
  docker compose -p "$OTHER_PROJECT" -f "$CLONE/docker-compose.yml" down -v --remove-orphans \
    >>"$WORK/remove-other-project.log" 2>&1
}

# COMPOSE_PROJECT_NAME exported (from another project) → bin/et still runs event-tickets.
ac3_project_name() {
  local name="COMPOSE_PROJECT_NAME=$OTHER_PROJECT"
  check "$name: precondition: down, nothing of $PROJECT running" down_clean down-project-pre
  check "$name: precondition: no $OTHER_PROJECT container exists" other_project_absent
  OTHER_USED=1
  run up-project up_other_project
  check "$name: bin/et up exits 0 (log: $WORK/up-project.out, $WORK/up-project.err)" rc_is 0
  check "$name: db, web and css run under project $PROJECT" all_services_running
  check "$name: no container (any state) exists under project $OTHER_PROJECT" other_project_absent
  # A second up while the stack runs: the unset must come before pick_port, whose
  # `docker compose port web` reads the project name too; otherwise the reuse step finds no web
  # and the probe moves web to the next port.
  local first
  first=$(printed_port up-project)
  run up-project-again up_other_project
  check "$name: second bin/et up exits 0 (log: $WORK/up-project-again.out, .err)" rc_is 0
  check "$name: second bin/et up reuses port ${first:-none} (got: '$(tail -n 1 "$WORK/up-project-again.out")')" \
    last_line_is_app_url up-project-again "${first:-none}"
  # A `docker compose run` subcommand too: an unset placed only in the up/down branches would
  # pass the checks above, while setup, rails, rspec and check ran under the other project.
  runc runner-project runner_other_project
  check "$name: bin/et rails runner reaches event_tickets_development (log: $WORK/runner-project.log)" \
    db_answers "$WORK/runner-project.log" development
  check "$name: still no container (any state) under project $OTHER_PROJECT after rails runner" \
    other_project_absent
  runc down-project down_other_project
  check "$name: bin/et down exits 0 (log: $WORK/down-project.log)" rc_is 0
  check "$name: nothing of $PROJECT running after down" nothing_running
  check "$name: no $OTHER_PROJECT container left after down" other_project_absent
  remove_other_project
  # Harness hygiene, not the AC: stays red until the made-up project is really gone, and the EXIT
  # trap tries once more.
  if check "cleanup: no container or volume of $OTHER_PROJECT left (log: $WORK/remove-other-project.log)" \
    other_project_gone; then OTHER_USED=""; fi
}

# css never becomes healthy → up fails at the 120 s --wait-timeout. Through a compose override in
# $WORK (the tracked docker-compose.yml is never edited): `sleep infinity` builds no CSS, and a
# 300 s start_period keeps css in `starting` instead of `unhealthy`. Otherwise --wait would
# return after ~50 s (20 s start_period + 15 × 2 s), and the timeout would never be exercised.
ac3_unhealthy() {
  local override="$WORK/css-never-healthy.yml" t0 elapsed
  printf 'services:\n  css:\n    command: ["sleep", "infinity"]\n    healthcheck:\n      start_period: 300s\n' >"$override"
  check "css never healthy: precondition: down, nothing of $PROJECT running" down_clean down-unhealthy-pre
  # The bind mount keeps the CSS built by the happy path; `test -s` would pass on it.
  rm -f app/assets/builds/tailwind.css
  t0=$SECONDS
  runc up-unhealthy env COMPOSE_FILE="docker-compose.yml:$override" bin/et up
  elapsed=$((SECONDS - t0))
  check "css never healthy: bin/et up exits non-zero (log: $WORK/up-unhealthy.log)" rc_nonzero
  check "css never healthy: no 'App:' line (stdout and stderr of up)" lacks_fixed "$WORK/up-unhealthy.log" "App:"
  check "css never healthy: not a port-bind failure" \
    lacks "$WORK/up-unhealthy.log" "address already in use\|port is already allocated"
  check "css never healthy: up returned at the 120 s wait timeout (${elapsed}s in 115..150)" \
    test "$elapsed" -ge 115 -a "$elapsed" -le 150
  check "css never healthy: tracked docker-compose.yml is unchanged" git diff --quiet -- docker-compose.yml
  runc down-unhealthy env COMPOSE_FILE="docker-compose.yml:$override" bin/et down
}

# Post-check cases (spec revision 4, T8b): compose returns 0 while a service is not healthy —
# deterministic ways into the state the compose wait-timeout exit 0 (1 in 5 runs, test plan
# "Compose wait timeout") reaches by chance. bin/et up must refuse: AC-3 "returns only after
# both web and css are healthy".
#
# css has no healthcheck → compose counts the running container as ready and --wait returns 0
# at once; its Health is empty.
ac3_no_healthcheck() {
  local override="$WORK/css-no-healthcheck.yml"
  printf 'services:\n  css:\n    command: ["sleep", "infinity"]\n    healthcheck:\n      disable: true\n' >"$override"
  check "css without healthcheck: precondition: down, nothing of $PROJECT running" down_clean down-nohc-pre
  run up-nohc env COMPOSE_FILE="docker-compose.yml:$override" bin/et up
  check "css without healthcheck: bin/et up exits 1 (log: $WORK/up-nohc.out, $WORK/up-nohc.err)" rc_is 1
  check "css without healthcheck: 'css is not healthy' on stderr" has_fixed "$WORK/up-nohc.err" "css is not healthy"
  check "css without healthcheck: no 'App:' line on stdout" lacks_fixed "$WORK/up-nohc.out" "App:"
  # Spec: the stack is left running for `bin/et logs`; bin/et down stops it.
  check "css without healthcheck: the stack is left running after the failed up" all_services_running
  check "css without healthcheck: tracked docker-compose.yml is unchanged" git diff --quiet -- docker-compose.yml
  runc down-nohc env COMPOSE_FILE="docker-compose.yml:$override" bin/et down
}

# The mirror case: web has no healthcheck, css is the real watcher. The post-check (T8b) must
# cover both services, not only css. The CSS is rebuilt by the watcher (the cases above deleted it).
ac3_web_no_healthcheck() {
  local override="$WORK/web-no-healthcheck.yml"
  printf 'services:\n  web:\n    healthcheck:\n      disable: true\n' >"$override"
  local p
  check "web without healthcheck: precondition: down, nothing of $PROJECT running" down_clean down-webnohc-pre
  # Through ET_PORT (port step 1), so the post-check is seen on that branch too; the other cases
  # take step 3 (probe) and ac3_now_unhealthy step 2 (reuse).
  p=$(lowest_free)
  run up-webnohc env COMPOSE_FILE="docker-compose.yml:$override" ET_PORT="${p:-3009}" bin/et up
  check "web without healthcheck (ET_PORT=${p:-3009}): bin/et up exits 1 (log: $WORK/up-webnohc.out, $WORK/up-webnohc.err)" rc_is 1
  check "web without healthcheck: 'web is not healthy' on stderr" has_fixed "$WORK/up-webnohc.err" "web is not healthy"
  check "web without healthcheck: no 'App:' line on stdout" lacks_fixed "$WORK/up-webnohc.out" "App:"
  runc down-webnohc env COMPOSE_FILE="docker-compose.yml:$override" bin/et down
}

# Both web and css sleep with their real probes and a 300 s start period, so both stay
# `starting`; --wait=false (after --wait in bin/et's compose call, the last one wins) makes
# compose return 0 at once. Covers the `starting` branch that the no-healthcheck cases miss.
ac3_still_starting() {
  local override="$WORK/still-starting.yml"
  printf 'services:\n  web:\n    command: ["sleep", "infinity"]\n    healthcheck:\n      start_period: 300s\n  css:\n    command: ["sleep", "infinity"]\n    healthcheck:\n      start_period: 300s\n' >"$override"
  check "still starting: precondition: down, nothing of $PROJECT running" down_clean down-starting-pre
  # The CSS from the cases above would pass css's `test -s` probe.
  rm -f app/assets/builds/tailwind.css
  run up-starting env COMPOSE_FILE="docker-compose.yml:$override" bin/et up --wait=false
  check "still starting: bin/et up --wait=false exits 1 (log: $WORK/up-starting.out, $WORK/up-starting.err)" rc_is 1
  check "still starting: 'web is not healthy' on stderr (web is checked first)" \
    has_fixed "$WORK/up-starting.err" "web is not healthy"
  check "still starting: only the first failure is reported (no 'css is not healthy')" \
    lacks_fixed "$WORK/up-starting.err" "css is not healthy"
  check "still starting: no 'App:' line on stdout" lacks_fixed "$WORK/up-starting.out" "App:"
  runc down-starting env COMPOSE_FILE="docker-compose.yml:$override" bin/et down
}

# css turns `unhealthy` (a probe that always fails, one retry), web is healthy, and a second
# `up --wait=false` on the running stack makes compose return 0 without touching it. Covers the
# `unhealthy` branch (a post-check matching the substring "healthy" would pass every other case)
# and port step 2 (web's port is reused).
css_unhealthy_web_healthy() {
  [ -n "$(project_containers --filter label=com.docker.compose.service=css --filter health=unhealthy)" ] && healthy web
}
ac3_now_unhealthy() {
  local override="$WORK/css-unhealthy.yml" i
  printf 'services:\n  css:\n    command: ["sleep", "infinity"]\n    healthcheck:\n      test: ["CMD", "false"]\n      start_period: 0s\n      interval: 1s\n      retries: 1\n' >"$override"
  check "now unhealthy: precondition: down, nothing of $PROJECT running" down_clean down-unh-pre
  rm -f app/assets/builds/tailwind.css
  # The first up fails on css (compose --wait sees it unhealthy); its result is not the point.
  run up-unh-first env COMPOSE_FILE="docker-compose.yml:$override" bin/et up
  for i in $(seq 1 60); do css_unhealthy_web_healthy && break; sleep 1; done
  if check "now unhealthy: precondition: css is unhealthy and web healthy (60 s)" css_unhealthy_web_healthy; then
    run up-unh env COMPOSE_FILE="docker-compose.yml:$override" bin/et up --wait=false
    check "now unhealthy: bin/et up --wait=false on the running stack exits 1 (log: $WORK/up-unh.out, $WORK/up-unh.err)" rc_is 1
    check "now unhealthy: 'css is not healthy' on stderr" has_fixed "$WORK/up-unh.err" "css is not healthy"
    check "now unhealthy: web, which is healthy, is not reported" lacks_fixed "$WORK/up-unh.err" "web is not healthy"
    check "now unhealthy: no 'App:' line on stdout" lacks_fixed "$WORK/up-unh.out" "App:"
  fi
  runc down-unh env COMPOSE_FILE="docker-compose.yml:$override" bin/et down
}

# A `docker` wrapper first on PATH fails every `docker compose … ps …` call and passes the rest
# to the real binary. Spec: the post-check's `ps` sits inside `|| h=""`, so a failing ps still
# reaches the message instead of ending bin/et silently under set -e.
ac3_ps_fails() {
  local wrap="$WORK/ps-fails" real
  real=$(command -v docker)
  mkdir -p "$wrap"
  cat >"$wrap/docker" <<WRAP
#!/bin/sh
if [ "\$1" = compose ]; then
  for a in "\$@"; do [ "\$a" = ps ] && exit 1; done
fi
exec "$real" "\$@"
WRAP
  chmod +x "$wrap/docker"
  check "ps fails: precondition: down, nothing of $PROJECT running" down_clean down-psfail-pre
  run up-psfail env PATH="$wrap:$PATH" bin/et up
  check "ps fails: bin/et up exits 1 (log: $WORK/up-psfail.out, $WORK/up-psfail.err)" rc_is 1
  check "ps fails: 'web is not healthy' on stderr (the failure reaches the message)" \
    has_fixed "$WORK/up-psfail.err" "web is not healthy"
  check "ps fails: no 'App:' line on stdout" lacks_fixed "$WORK/up-psfail.out" "App:"
  runc down-psfail bin/et down
}

oneoff_running() { [ -n "$(project_containers --filter label=com.docker.compose.oneoff=True)" ]; }
# stop_oneoffs — remove this project's one-off containers and the background `compose run`
stop_oneoffs() {
  local ids
  ids=$(docker ps -aq --filter "label=com.docker.compose.project=$PROJECT" --filter label=com.docker.compose.oneoff=True 2>/dev/null)
  if [ -n "$ids" ]; then docker rm -f $ids >/dev/null 2>&1; fi
  if [ -n "$ONEOFF_PID" ]; then kill "$ONEOFF_PID" 2>/dev/null; wait "$ONEOFF_PID" 2>/dev/null; ONEOFF_PID=""; fi
}

# A one-off web (what bin/et rails/console/check start) inherits web's healthcheck and stays
# `starting`. On Compose v5.0.2 plain `ps web` does not list it, `ps -a` does: the post-check
# must use plain ps, or `up` fails a healthy stack while a console is open. A regression guard:
# green on today's bin/et, red for a T8b that uses `ps -a`.
ac3_oneoff_running() {
  local i
  check "one-off running: precondition: down, nothing of $PROJECT running" down_clean down-oneoff-pre
  # sleep infinity: a one-off that exits during a slow `up` would let a `ps -a` post-check pass.
  docker compose run --rm -T web sleep infinity </dev/null >"$WORK/oneoff.log" 2>&1 &
  ONEOFF_PID=$!
  for i in $(seq 1 60); do oneoff_running && break; sleep 1; done
  if check "one-off running: precondition: a one-off web container runs (log: $WORK/oneoff.log)" oneoff_running; then
    run up-oneoff bin/et up
    check "one-off running: bin/et up exits 0 (log: $WORK/up-oneoff.out, $WORK/up-oneoff.err)" rc_is 0
    check "one-off running: last stdout line is an App URL (got: '$(tail -n 1 "$WORK/up-oneoff.out")')" \
      test -n "$(printed_port up-oneoff)"
    check "one-off running: the one-off still ran when up returned (the case tested something)" oneoff_running
  fi
  stop_oneoffs
  runc down-oneoff bin/et down
}

ac4() {
  start AC-4 "bin/et check passes"
  need_bin_et || return
  check "bin/ci and config/ci.rb are deleted (bin/et check is the only entry point)" absent bin/ci config/ci.rb
  rm -rf coverage
  runc check bin/et check
  check "bin/et check exits 0 (log: $WORK/check.log)" rc_is 0
  check "steps run in order: rubocop → brakeman → bundler-audit → rspec" \
    in_order "$WORK/check.log" "==> rubocop" "==> brakeman" "==> bundler-audit" "==> rspec"
  check "rspec: at least the 3 smoke examples, 0 failures, none pending" three_smoke_examples_green
  check "coverage/coverage.json written" test -s coverage/coverage.json
  # Repo-relative keys are what lets Codecov match the files without a path fix (no codecov.yml).
  if check "jq is installed (parses coverage.json)" installed jq; then
    jq -r '.coverage | keys[]' coverage/coverage.json >"$WORK/coverage-keys" 2>"$WORK/coverage-keys.err"
    check "coverage.json file keys include app/… files (see $WORK/coverage-keys)" grep -q '^app/' "$WORK/coverage-keys"
    check "coverage.json file keys are repo-relative: none starts with /" lacks "$WORK/coverage-keys" '^/'
  fi
  check "spec_helper.rb comment no longer mentions codecov.yml or /rails/ paths" stale_comment_gone
  runc eager-load env CI=true RAILS_ENV=test bin/et rails runner 'puts "eager_load=#{Rails.application.config.eager_load}"'
  check "test env eager-loads when CI is set (log: $WORK/eager-load.log)" has_fixed "$WORK/eager-load.log" "eager_load=true"
}

stale_comment_gone() { lacks_fixed spec/spec_helper.rb "codecov.yml" && lacks_fixed spec/spec_helper.rb "/rails/"; }

three_smoke_examples_green() {
  local summary count
  summary=$(grep -E '^[0-9]+ examples?, 0 failures' "$WORK/check.log" | tail -1)
  [ -n "$summary" ] || return 1
  count=${summary%% *}
  [ "$count" -ge 3 ] && ! printf '%s' "$summary" | grep -q pending
}

ac5() {
  start AC-5 "bin/et check fails fast"
  need_bin_et || return
  local helper=app/helpers/application_helper.rb health=spec/requests/health_spec.rb
  check "precondition: $helper and $health exist" test -f "$helper" -a -f "$health" || return

  # Case 1: a RuboCop offense stops the chain before brakeman.
  backup "$helper"
  inject_after "$helper" "module ApplicationHelper" "  def smoke_offense = 'single quotes'"
  if check "case 1: offense injected" has_fixed "$helper" "smoke_offense"; then
    runc fail-rubocop bin/et check
    check "case 1: exits non-zero (log: $WORK/fail-rubocop.log)" rc_nonzero
    check "case 1: failed on Style/StringLiterals" has_fixed "$WORK/fail-rubocop.log" "Style/StringLiterals"
    check "case 1: ==> rubocop ran" has_fixed "$WORK/fail-rubocop.log" "==> rubocop"
    check "case 1: brakeman, bundler-audit, rspec did not run" stopped_after_rubocop
  fi
  restore_all

  # Case 2: a failing example fails the check.
  backup "$health"
  inject_after "$health" "have_http_status(:ok)" "    expect(1).to eq(2)"
  if check "case 2: failing expectation injected" has_fixed "$health" "expect(1).to eq(2)"; then
    runc fail-rspec bin/et check
    check "case 2: exits non-zero (log: $WORK/fail-rspec.log)" rc_nonzero
    check "case 2: failed in rspec with 1 failure" in_order "$WORK/fail-rspec.log" "==> rspec" "1 failure"
  fi
  restore_all

  # Case 3: an uncovered 15-statement method drops coverage below 90%.
  backup "$helper"
  inject_after "$helper" "module ApplicationHelper" "$(uncovered_method)"
  if check "case 3: uncovered method injected" has_fixed "$helper" "smoke_uncovered"; then
    runc fail-coverage bin/et check
    check "case 3: exits non-zero (log: $WORK/fail-coverage.log)" rc_nonzero
    check "case 3: the chain reached rspec (rubocop-clean method)" has_fixed "$WORK/fail-coverage.log" "==> rspec"
    check "case 3: passed rubocop/brakeman/bundler-audit and all examples" \
      in_order "$WORK/fail-coverage.log" "==> rspec" " 0 failures"
    check "case 3: SimpleCov minimum-coverage message" \
      has_fixed "$WORK/fail-coverage.log" "below the expected minimum coverage (90.00%)"
    # Same low coverage, focused run: the gate is off without CI and on with CI.
    runc low-focused bin/et rspec "$health"
    check "case 3: focused run, CI unset: exits 0 despite low coverage (log: $WORK/low-focused.log)" rc_is 0
    runc low-focused-ci env CI=true bin/et rspec "$health"
    check "case 3: focused run, CI=true: exits non-zero (log: $WORK/low-focused-ci.log)" rc_nonzero
    check "case 3: focused run, CI=true: SimpleCov minimum-coverage message" \
      has_fixed "$WORK/low-focused-ci.log" "below the expected minimum coverage (90.00%)"
  fi
  restore_all

  # A focused run on the clean tree, CI unset, is not failed by the threshold.
  runc focused bin/et rspec "$health"
  check "focused run: exits 0 (log: $WORK/focused.log)" rc_is 0
  check "focused run: 1 example, 0 failures" has_fixed "$WORK/focused.log" "1 example, 0 failures"
  check "focused run: no coverage failure" lacks_fixed "$WORK/focused.log" "minimum coverage"
}

stopped_after_rubocop() {
  local log="$WORK/fail-rubocop.log"
  lacks_fixed "$log" "==> brakeman" && lacks_fixed "$log" "==> bundler-audit" && lacks_fixed "$log" "==> rspec"
}

# The spec's never-called method: 15 body lines of `puts "line N"`, written as \n-separated text
# for inject_after. Baseline 10 / 10 lines → 11 / 26 (~42%).
uncovered_method() {
  local text="  def smoke_uncovered" i
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do text="$text\n    puts \"line $i\""; done
  printf '%s' "$text\n  end"
}

ac6() {
  start AC-6 "CI"
  local ci=.github/workflows/ci.yml
  if ! check "$ci exists" test -f "$ci"; then return; fi
  check "workflow is named CI" has "$ci" '^name: CI$'
  # Parsed, not grepped: `pull_request` also appears in the concurrency expression. Psych reads
  # the `on:` key as true.
  runc ci-triggers bin/et rails runner \
    'on = YAML.load_file(".github/workflows/ci.yml").then { |w| w["on"] || w[true] }; puts "triggers=#{on.keys.map(&:to_s).sort.join(",")} push=#{on.fetch("push", {}).keys.sort.join(",")}:#{Array(on.dig("push", "branches")).join(",")}"'
  # The whole line must match: no extra trigger (workflow_dispatch, schedule) and no extra
  # push filter (tags, a second branch).
  check "triggers: pull_request and push to main only (log: $WORK/ci-triggers.log)" \
    grep -qx "triggers=pull_request,push push=branches:main" "$WORK/ci-triggers.log"
  check "cancels superseded runs only for pull requests" has_fixed "$ci" "github.event_name == 'pull_request'"
  check "steps: bake (layer cache) → bin/et setup → bin/et check → Codecov" \
    in_order "$ci" "docker/bake-action@" "bin/et setup" "bin/et check" "codecov/codecov-action@"
  check "layer cache uses the GitHub Actions cache" has_fixed "$ci" "type=gha"
  # Without load: true the cached image stays in buildx and bin/et setup rebuilds it uncached.
  check "bake loads the image into Docker (load: true), so bin/et setup reuses it" has "$ci" 'load: *true'
  check "bake builds the web target (tagged event-tickets-dev by compose)" has "$ci" 'targets: *web'
  check "uploads coverage/coverage.json" has_fixed "$ci" "coverage/coverage.json"
  check "uploads only that file (disable_search: true, not .resultset.json)" has "$ci" 'disable_search: *true'
  check "a rejected upload does not turn CI red (fail_ci_if_error: false)" has "$ci" 'fail_ci_if_error: *false'
  check "no native Ruby CI left (generated workflow replaced)" no_setup_ruby
  check "no codecov.yml: the report paths already are repo paths" no_codecov_config

  if ! check "gh is installed" installed gh; then return; fi
  # Only the CI workflow counts: Codecov statuses must never turn the PR red (spec, Approach).
  run pr-checks gh pr checks "$FEATURE_BRANCH" --repo "$REPO" --json workflow,bucket \
    --jq '[.[] | select(.workflow == "CI")] | (length > 0 and all(.bucket == "pass"))'
  check "CI workflow is green on the $FEATURE_BRANCH PR (log: $WORK/pr-checks.out)" has_fixed "$WORK/pr-checks.out" "true"

  local red_run
  red_run=$(gh run list --repo "$REPO" --workflow ci.yml --branch "$RED_BRANCH" \
    --json databaseId,conclusion --jq '[.[] | select(.conclusion == "failure")][0].databaseId' 2>/dev/null)
  if check "red proof: a CI run on $RED_BRANCH failed" test -n "$red_run" -a "$red_run" != null; then
    run red-log gh run view "$red_run" --repo "$REPO" --log-failed
    check "red proof: it failed because of the injected example (1 failure)" has_fixed "$WORK/red-log.out" "1 failure"
  fi
  run red-pr gh pr list --repo "$REPO" --head "$RED_BRANCH" --state closed --json number --jq length
  check "red proof: its draft PR is closed" test "$(cat "$WORK/red-pr.out")" -ge 1 2>/dev/null
  run red-branch git ls-remote --heads "https://github.com/$REPO.git" "$RED_BRANCH"
  check "red proof: branch $RED_BRANCH is deleted on GitHub" rc_is_0_and_empty red-branch

  manual "Codecov report for the PR head commit lists files under app/:
          https://app.codecov.io/gh/$REPO/commit/\$(gh pr view $FEATURE_BRANCH --repo $REPO --json headRefOid --jq .headRefOid)"
}

no_setup_ruby() { ! grep -rq "ruby/setup-ruby" .github/workflows; }
# Codecov reads its config from any of these names, in the root or in .github/
no_codecov_config() { absent codecov.yml .codecov.yml codecov.yaml .codecov.yaml .github/codecov.yml .github/.codecov.yml .github/codecov.yaml .github/.codecov.yaml; }
rc_is_0_and_empty() { rc_is 0 && empty "$WORK/$1.out"; }

ac7() {
  start AC-7 "README"
  if ! check "README.md exists" test -f README.md; then return; fi
  check "first heading names the project" grep -qiE '^# .*event tickets' README.md
  check "not the README generated by rails new" lacks_fixed README.md "This README would normally document"
  check "CI badge links to its page" has_fixed README.md "]($CI_BADGE)](http"
  check "Codecov badge links to its page" has_fixed README.md "]($CODECOV_BADGE)](http"
  check "Quickstart names Docker as the requirement" has_fixed README.md "Docker"
  check "Quickstart: bin/et setup" has_fixed README.md "bin/et setup"
  check "Quickstart: bin/et up" has_fixed README.md "bin/et up"
  check "Quickstart: http://127.0.0.1:3000 (the URL bin/et up prints when 3000 is free)" has_fixed README.md "http://127.0.0.1:3000"
  check "links to docs/" has_fixed README.md "](docs/"
  check "CI badge URL returns 200 with an SVG" serves_svg "$CI_BADGE" ci-badge
  check "Codecov badge URL returns 200 with an SVG" serves_svg "$CODECOV_BADGE" codecov-badge
  manual "README has a one-paragraph pitch (read it)"
}

serves_svg() {
  local code
  code=$(curl -sL --max-time 15 -o "$WORK/$2.svg" -w '%{http_code}' "$1")
  [ "$code" = 200 ] && grep -q "<svg" "$WORK/$2.svg"
}

ac8() {
  start AC-8 "Docs match reality"
  need_bin_et || return
  run help-8 bin/et help
  awk '/^## Commands/ { f = 1; next } /^## / { f = 0 } f' CLAUDE.md >"$WORK/commands.md"
  # <name> = the first word after `bin/et` inside a backticked span (`bin/et rails runner '…'` → rails)
  grep -o '`[^`]*`' "$WORK/commands.md" | grep -o 'bin/et [a-z][a-z-]*' | awk '{ print $2 }' | sort -u >"$WORK/claude-names"
  usage_names "$WORK/help-8.out" >"$WORK/help-names"
  check "CLAUDE.md Commands names exactly the subcommands of bin/et help (diff $WORK/claude-names $WORK/help-names)" \
    same_file "$WORK/claude-names" "$WORK/help-names"
  check "CLAUDE.md Commands says to run bin/et setup after pulling Gemfile changes" commands_mention_gemfile
  check "CLAUDE.md Commands no longer says 'Not available yet'" lacks_fixed "$WORK/commands.md" "Not available yet"
  check "CLAUDE.md Commands mentions ET_PORT (the up port override)" has_fixed "$WORK/commands.md" "ET_PORT"
  # The port varies (bin/et up prints it), so neither may name a host:port app URL.
  check "CLAUDE.md Commands names no fixed app URL (e.g. http://localhost:3000)" no_fixed_url "$WORK/commands.md"
  check "bin/et help names no fixed app URL" no_fixed_url "$WORK/help-8.out"

  check "project.md says Ruby 4.0" has_fixed docs/project.md "Ruby 4.0"
  check "project.md no longer says Ruby 3.4" lacks_fixed docs/project.md "Ruby 3.4"
  bullet "CI" >"$WORK/ci-line"
  check "project.md CI line: bin/et check" has_fixed "$WORK/ci-line" "bin/et check"
  check "project.md CI line: Docker" has_fixed "$WORK/ci-line" "Docker"
  check "project.md CI line: Codecov" has_fixed "$WORK/ci-line" "Codecov"
  check "project.md CI line: no Postgres service container" lacks_fixed "$WORK/ci-line" "service container"
  bullet "Local run" >"$WORK/local-line"
  check "project.md Local run line: bin/et setup" has_fixed "$WORK/local-line" "bin/et setup"
  check "project.md Local run line: bin/et up" has_fixed "$WORK/local-line" "bin/et up"
  check "project.md Local run line: no docker compose up" lacks_fixed "$WORK/local-line" "docker compose up"
  check "project.md Local run line: no bin/setup" lacks_fixed "$WORK/local-line" "bin/setup"
  check "ADR 0001 is accepted" grep -q '^\*\*Status:\*\* accepted' docs/adr/0001-docker-everywhere-via-bin-et.md
}

no_fixed_url() { ! grep -qE '(localhost|127\.0\.0\.1|0\.0\.0\.0):[0-9]' "$1"; }
commands_mention_gemfile() { has_fixed "$WORK/commands.md" "Gemfile" && has_fixed "$WORK/commands.md" "bin/et setup"; }

# bullet NAME — the "- **NAME…" bullet of docs/project.md with its continuation lines
bullet() {
  awk -v name="- **$1" 'index($0, name) == 1 { f = 1; print; next } f && /^(- |#|$)/ { f = 0 } f' docs/project.md
}

# --- main --------------------------------------------------------------------------------------

if [ $# -eq 0 ]; then set -- AC-2 AC-4 AC-5 AC-6 AC-7 AC-8; fi
if [ "$1" = all ]; then set -- AC-1 AC-2 AC-3 AC-4 AC-5 AC-6 AC-7 AC-8; fi

for arg in "$@"; do
  case "$arg" in
    AC-[1-8]) ;;
    *) printf 'usage: %s [all | AC-1 … AC-8]\n' "$0" >&2; exit 2 ;;
  esac
done

selected=" $* "
for ac in AC-1 AC-2 AC-3 AC-4 AC-5 AC-6 AC-7 AC-8; do
  case "$selected" in *" $ac "*) "ac${ac#AC-}" ;; esac
done

printf '\n%d checks, %d failed\n' "$CHECKS" "$FAILED"
[ -n "$MANUAL" ] && printf 'Manual checks:%s\n' "$MANUAL"
if [ "$FAILED" -gt 0 ]; then
  printf 'Failed:%s\nLogs: %s\n' "$FAILURES" "$WORK"
  exit 1
fi
