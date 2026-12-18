# A play page submit runs outside the LiveView process

- **Date:** 2026-12-18, Bobby, issue 1053
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1053)

## Decision

- The play page stores each player submit as a `submit.pending` row in `session_events` and runs it in a task under `TalesForge.TaskSupervisor`. The submit event returns at once, so `submit_received` does not wait for Jev or the narrator.
- The task is registered per session. On mount, the page shows the pending action and keeps the input disabled while the task or a turn job runs. A pending row with no running task and no new turn becomes a failure line in the story.
- The client watchdog counts a submit as lost only when the socket was down on submit or no acknowledgement came within 35 seconds. The form carries `data-busy`, and the client lock ends when it goes back to false.

## Why

- The acknowledgement was sent inside the submit event, so it reached the browser only after the slow work. A slow first reply made the watchdog report a submit that the server had.
- Work inside the LiveView process died with a reload, so a chronicle reply in flight was lost.
- An Oban job would give the same stored state, but the Oban test engine runs a job inside the caller, so tests could not see the acknowledgement before the reply.

## Alternatives rejected

- Oban job for the submit: the inline test engine hides the early acknowledgement.
- `start_async` in the LiveView: the task is linked to the LiveView and dies with a reload.
