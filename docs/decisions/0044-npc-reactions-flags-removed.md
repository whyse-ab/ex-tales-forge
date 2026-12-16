# The turn has no NPC reactions and no NPC dialogue memory

- **Date:** 2026-12-15, Bobby, issue 934
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 934)

## Decision

- The flags `NPC_REACTIONS` and `NPC_DIALOGUE_MEMORY` are removed, and `NPC_REACTIONS_TIMEOUT_MS` with them. Both flags were off in prod, so the off path is the only path now.
- The NPC reaction prototype is deleted: the reactions step of the turn, `TalesForge.Characters.Reactions` (the Jev call before the GM call), the `npc` adapter, the `npcs` field of the turn, the `{:feel, mood}` Intention and the "NPC reactions" prompt section. It stays in git history.
- The NPC dialogue memory is deleted: `TalesForge.Characters.Memory.Dialogue`, the repetition guard, the "NPC dialogue memory" prompt section and the `turn.npc_repeat` event. The turn does not write `world_state["npc_memory"]`.
- The first meeting reads the NPC's memories and the relationship score. It does not read the dialogue lines.
- An old session that has `npc_memory` in its world state loads and plays. The turn does not read the key. Old saves can be reset.
- The per-NPC exchange history (#848, from ledger facts) and the character memory (`TalesForge.Characters.Memory`: fading, compression) stay.

## Why

- Fredrik, 2026-12-14: no feature flags, and no parallel old and new paths. Tests are the safety net.
- An unclear intent makes the NPC ask in character in the ledger talk path ([0026](0026-npc-offer-is-a-command.md)), not in this reaction prototype.
- If NPC reactions come back, they come back as ordinary commands ([0031](0031-mud-engine-ai-for-delight.md), later ideas), not as a Jev side call.
- One path is easier to read, to test and to change.
