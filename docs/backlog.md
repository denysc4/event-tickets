# Backlog

Tasks that are not roadmap steps. Lives here until the GitHub repo exists (roadmap step 1);
then each item moves to a GitHub Issue and this file links to it. Newest first.

| Added | Task | Notes |
|---|---|---|
| 2026-11-30 | **Dev URLs: Action Cable origin and mailer port** | `bin/et up` prints `http://127.0.0.1:<port>` with a port from 3000–3009 or `ET_PORT`. In development, Action Cable allows only `/https?:\/\/localhost:\d+/` origins, so the first `turbo_stream_from` page opened at the printed URL is rejected (`Request origin not allowed`), and `config.action_mailer.default_url_options` hardcodes `port: 3000`, so dev mail links can hit another app. Fix with the first Turbo Stream (step 4) / first mailer (step 5): allow `127.0.0.1` origins; pass the chosen port into `web` (e.g. `APP_PORT: ${ET_PORT:-3000}`) and read it. From the 01-skeleton review, findings 2–3 |
| 2026-11-29 | **Per-checkout compose project name** | `docker-compose.yml` fixes `name: event-tickets`, so every checkout or git worktree shares the containers and the `pgdata` / `bundle` volumes — from step 2, one dev/test DB for branches with different migrations. Derive `COMPOSE_PROJECT_NAME` from the directory in `bin/et` (and keep the fresh-state guard in `spec/smoke/skeleton.sh` working). Until then: one checkout per machine (ADR 0001). From the 01-skeleton critique, rounds 3–4 |
| 2026-11-27 | **Pipeline visualization** | Visualize the `/et-*` pipeline (stages, gates, loops, artifacts) and ideally the live status of each feature from `roadmap.md`. Scope and form (mermaid in `docs/pipeline.md`, HTML page, …) to be decided |
