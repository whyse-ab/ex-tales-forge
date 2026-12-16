# The old Workflow board is removed from Tales Forge

- **Date:** 2026-12-16, Bobby, issue 963
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 963)

## Decision

- The redirects of the old Workflow URLs (`/team`, `/admin/founders/decisions`, `/admin/docs`, `/admin/docs-files`, `/internal/board`, `/internal/chat`, `/internal/images`, `/internal/work-log`, `/internal/workflow`, `/webhooks/github`) are removed. These paths give 404 on Tales Forge. `TalesForgeWeb.WorkflowRedirectController` is deleted.
- `/team/presentation` still redirects to the frozen presentation at `/admin/team/presentation`.
- A new migration drops the Workflow leftovers: the board, chat, image, work-log, collab and inbox tables and `admin_magic_tokens`, in `public` and in the schema `workflow`; the other Workflow tables in `workflow`; `public.workflow_schema_migrations`; and then the schema `workflow`.
- The `down` of the migration is irreversible. It recreates nothing.
- `/internal/product/*`, `WorkflowClient` and the work-log push stay. Workflow still uses them.
- The `test` alias runs `ecto.migrate --quiet --log-level warning`, so `mix test` prints no migration SQL.

## Why

- Workflow lives in its own app (whyse-workflow) with its own database. It reads Tales Forge only through `/internal/product/*`.
- The redirects were for 30 days. The 30 days ended in November.
- Fredrik, 2026-12-14: hobby mode, no parallel paths, old data may be dropped.

## Link

- Issue [#963](https://github.com/whyse-ab/ex-tales-forge/issues/963)
