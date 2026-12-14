# An NPC tells each hook once, and the game records it

- **Date:** 2026-12-14, Bobby, issue 899
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 899)
- **Builds on:** [0009, The engine decides, the AIs speak](0009-engine-decides-ais-speak.md), [0017, The AI is a dispatcher](0017-ai-is-a-dispatcher.md), [0001, Agendas, not a main arc](0001-agendas-not-main-arc.md)

## Decision

- A pack hook is an object: `{"id": ..., "names": [...], "text": ...}`. The id is unique for the NPC. `names` are the key names that tell the game the hook was told. The prompt shows only `text`.
- Key names are proper names only (for example "Osric"). A hook that names no person or group has no `names`, and the game never records it as told. It stays in the prompt.
- One `hooks_told` row is the fact "this NPC told this player character about this hook" (NPC character, player character, hook id; unique). The game writes it after a stored turn (`TalesForge.Game.HooksTold`), for each present NPC whose hook the narration names. The GM never writes it.
- The GM prompt lists only the hooks of an NPC that are not told to the player character. An NPC with no untold hook has no `hooks` key, so the task rule "offer one naturally" does not apply to it.
- An NPC row seeded before issue 899 keeps plain-text hooks. The prompt shows them as before, and the game does not record them.

## Why

Session c1b90ed0 (2026-12-10): Brenna pitched Osric in 4 of 4 replies. A "say it once" line in the prompt is not state. The game owns the fact in the database, in one place.
