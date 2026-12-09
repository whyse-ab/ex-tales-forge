# Plan: A1b record the turn fully

Card A1b of the admin epic (`docs/plans`, Case's epic plan #804). The next card, A1, is a read-only one-turn view at full Mac width. It reads only what this card stores.

**Decisions** (Case and Fredrik, 2026-12-09)
- Recording is always on and never changes what the GM is sent. It has no flag and needs no `fly.toml` change.
- `TURN_OUTCOME_RECORD` had two jobs. The recording job is deleted. The other job, the outcome record in the GM prompt, stays behind a flag, default off, now named `TURN_OUTCOME_IN_PROMPT`. A later gameplay card, with an eval, decides it.

**Schema** (add-only migration, no backfill)
- New table `turn_records`: session, `turn_number` (unique together), `gm_prompt` jsonb (`{"messages": [...]}`), `npc_purses` jsonb (slug to location and coins, after the turn). It is not on `turns`, because the play page loads all turns.
- New nullable `session_events.turn_number`, indexed with the session. Old events keep nil.

**Write**
- `Turn.Store` writes the record in the turn transaction after the traders step. The write is an upsert on (session, turn number), so a retry leaves one row. A failed write is logged and the turn goes on.
- Every event of the turn gets the turn number: the turn's events, `gm_reasoning`, and `world_fact` (the extract job carries the number in its `Job` struct).
- `turn.outcome` events are not NPC memories. Scene end turned every event at a place into a memory, so the recorded outcome would have reached later GM prompts.

**Sizes** (Gorim T1 to T4 in sequence, Postgres stored size)

| Per turn | Median | Max | 1000 turns |
|---|---|---|---|
| GM prompt | 27.0 KB | 27.1 KB | 27 MB |
| Outcome event | 354 B | 470 B | 0.4 MB |
| NPC purses (11) | 1.7 KB | 1.7 KB | 1.7 MB |

About 29 MB per 1000 turns. A shared-prefix table would save about 23 MB but adds a table and versions. Not worth it.

**A1 has what it needs.** Player text and GM reply are in `turns`. The Jev read is in `ai_calls`. The GM prompt and purses are in `turn_records`. What moved, and the place, are in `turn.outcome`. All of it is keyed by turn number.

**Tests.** The stored prompt equals the GM messages. Turns 2 to 4 share a tick and have turn numbers 2 to 4. The purses are saved. The GM messages are the same with and without recording. A retried write leaves one row. The `world_fact` event has the turn number. An outcome event is never a memory.

**Risk.** Each turn writes one more row of about 29 KB. Rollback: revert the PR. The table and column stay and cost nothing.

**Later (Kaizen).** Retention: prune `gm_prompt` of old turns (for example older than 90 days) once storage matters. The rest of the record is small.
