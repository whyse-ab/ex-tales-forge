# Chronicle-only story entries survive reload

- **Date:** 2026-12-18, Bobby, issue 1043
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1043)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md)

## Decision

- Every chronicle-only entry shown in the story (`/look`, `/skills`, an `ok` purchase, a clarifying question, or a refusal) is appended to `session_events` as a `chronicle.entry` row when resolved.
- Each row stores the player text, the shown engine line (nil when hidden, such as `/look` with prose, clarifying questions and refusals), the prose, and the outcome kind, with its UTC `inserted_at`.
- `TalesForge.Game.Sessions.transcript/1` merges these rows with scenes and turns by `inserted_at`, so the story after a reload matches the story the player saw live.

## Why

- Chronicle-only commands never create `turns` rows, so reloading the play page erased every chronicle-only exchange from the story.
- Storing the shown entry in `session_events` reuses the append-only session log with no new table.

## Alternatives rejected

- Add a dedicated `story_entries` table: `session_events` already stores session-scoped append-only events with UTC timestamps and sequence ordering.
- Rebuild narration from chronicle facts on reload: narration prose and clarifying questions are LLM text and cannot be reproduced from facts alone.
