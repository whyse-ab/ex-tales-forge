# The GM narrates the world, and the NPC Actor answers addressed talk

- **Date:** 2026-12-17, Fredrik, issue 1036
- **Status:** accepted (Fredrik, 2026-12-17, in issue 1036)
- **Builds on:** 0046 (`/say`), 0062 (a room line goes to the most likely responder), 0065 (a name is a fact)

## Decision

- Shape 1: each turn makes one LLM call.
- The GM narrator tells the world and the scenes. It uses only what the player character knows.
- The NPC Actor answers a `/say` or an `/ask` that has one NPC as its listener (`Chronicle.Say.read/1`, `Chronicle.Ask.read/1`). This includes the listener that `Commands.Listener` or `Commands.Responder` picks for words to the room.
- The NPC Actor prompt has only the mind of that one NPC: its name, looks, psyche (OCEAN, Maslow level, mood), stock and inventory, hooks and secrets, and memories. It also has the room as that NPC sees it, the recent talk between the character and that NPC, and the words or the `/ask` lead of this turn.
- The NPC Actor prompt has no sheet, psyche, stock, hooks, secrets or memories of another person.
- The NPC may give its own name when the character asks, or when it chooses to introduce itself.
- The reply goes to the turn's narrative. So `Chronicle.Introductions.follow/1` books `knows` when the NPC gives its name.
- All other turns keep the GM call: moves, `/look`, solo actions, words to the room that nobody answers, and refusals.
- Tales Forge is in hobby mode. So the NPC Actor replaces the GM call on these turns. There is no flag and no parallel path.

## Why

- The GM must not say things that the player character does not know. When the GM holds every NPC sheet, a name or a secret can come out in the prose.
- An NPC that has only its own mind answers in its own voice, and it can keep its own secrets.
- One call for each turn keeps the cost and the wait the same as before. Two calls in sequence (GM, then NPC) cost more and are slower.

## Link to issue/PR

- Issue [#1036](https://github.com/whyse-ab/ex-tales-forge/issues/1036).
