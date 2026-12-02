# GitHub webhooks

The GitHub webhook belongs to the Workflow app (`whyse-ab/workflow`,
`docs/github-webhooks.md` there). The Tales Forge instance of Workflow is
`whyse-flow-tales-forge-prod`.

## State on 2026-12-02

`whyse-ab/ex-tales-forge` has two repository webhooks (events
`check_suite`, `pull_request`, `push`, `workflow_run`):

| Hook id | Payload URL | State |
|---|---|---|
| 696608189 | `https://whyse-flow-tales-forge-prod.fly.dev/webhooks/github` | **Disabled** on 2026-12-02 (`active=false`, not deleted), per [the solo build process plan](plans/2026-12-02-solo-build-process.md) step 1 |
| 696608193 | `https://tales-forge-playtest.fly.dev/webhooks/github` | Unchanged (still active) |

The URL is the Tales Forge instance, not `https://whyse-workflow.fly.dev/webhooks/github`
(that host is the old proxy; no hook points at it). With hook 696608189
disabled, the `/team` PR feed and the board no longer get GitHub events. The
webhook was never a merge gate: main requires only `Test` and `Dialyzer`.

To turn it back on: `gh api -X PATCH repos/whyse-ab/ex-tales-forge/hooks/696608189 -F active=true`.
Use `-F` (typed), not `-f`: GitHub rejects the string `"true"`.

Removing a hook, or the secret `GITHUB_WEBHOOK_SECRET` from the product
apps, is a separate ask.
