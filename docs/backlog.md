# Backlog

Tasks that are not roadmap steps. Lives here until the GitHub repo exists (roadmap step 1);
then each item moves to a GitHub Issue and this file links to it. Newest first.

| Added | Task | Notes |
|---|---|---|
| 2026-11-29 | **Per-checkout compose project name** | `docker-compose.yml` fixes `name: event-tickets`, so every checkout or git worktree shares the containers and the `pgdata` / `bundle` volumes — from step 2, one dev/test DB for branches with different migrations. Derive `COMPOSE_PROJECT_NAME` from the directory in `bin/et` (and keep the fresh-state guard in `spec/smoke/skeleton.sh` working). Until then: one checkout per machine (ADR 0001). From the 01-skeleton critique, rounds 3–4 |
| 2026-11-27 | **Pipeline visualization** | Visualize the `/et-*` pipeline (stages, gates, loops, artifacts) and ideally the live status of each feature from `roadmap.md`. Scope and form (mermaid in `docs/pipeline.md`, HTML page, …) to be decided |
