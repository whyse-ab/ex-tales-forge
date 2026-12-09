# The engine decides, the AIs speak: three rings

- **Date:** 2026-12-09, agreed by Fredrik
- **Status:** accepted

## Context

Today the GM prompt carries game state, conversation history, the rules book and the layout of the inn. In the production prompt fixture the adventure rules alone are about 71% of the prompt. The LLM is asked to keep all of this consistent, and to write part of the next turn's state itself (`context_summary`, `npc_memory_updates`).

In Fredrik's Gavin session one player line appeared three times in one prompt: summed up in `Situation`, quoted in `Earlier turns`, and copied into Brenna's memories as "Player spoke to me: ...". NPC memories are stored in the database, but as copies of the player's words.

This follows our call-type rule: known structured input and output is an Elixir function, unstructured input with structured output is a Jev call, and only prose is an LLM call.

## Decision

1. **The engine decides, the AIs speak.** State and history live in the database and the engine. Only engine events change state. No AI writes state.
2. **Three rings around the player:**
   - **Ring 1, the character AI:** voices the NPC the player talks to. It gets deep context about that one person: persona and OCEAN, mood, its memories of the player as short facts, and the current conversation verbatim.
   - **Ring 2, the scene AI:** voices the room around the player. Cosmetic only: it may colour only people and objects that exist in the system, never add new ones. Its lines are never stored or reused. It runs only on turns where the engine fired an event.
   - **Ring 3, the world:** a probability-weighted state machine driven by character agendas. It moves only while the player plays, and reaches the player as rumours or as events that enter the scene.
3. **Characters move between rings.** When the player turns to the miner, the miner becomes ring 1 and the previous NPC drops into the scene.
4. **One place per fact in a prompt.** The current exchange is quoted once. Memories add only what the NPC remembers from before this conversation. Rules that the engine enforces are not sent to an AI. The AI never gets the map grid, only what the character sees.

```mermaid
flowchart LR
  W[Ring 3: weighted state machine] -->|events, rumours| E[Engine + DB]
  P[Player text] --> J[Jev: intent] --> E
  E --> C[Ring 1: character AI voices the NPC]
  E -->|only when an event fired| S[Ring 2: scene AI voices the room]
  C --> P
  S --> P
```

## Consequences

- The GM reply becomes prose only. The bookkeeping fields it returns today go away.
- NPC memories become short facts from engine events, in one store (`character_memories`), not transcript copies.
- The prompt shrinks a lot, mostly by dropping the rules book. Cost and the chance of invented payments go down.
- The scene ring needs its own data in the system: who is present, where they stand, what they are doing, objects in the room, and the engine events of this turn. Presence, positions, fixtures and mood exist today; activity and scene events do not.
- Risk: with less context, NPCs could feel forgetful or flat. Test first: write the small brief for 3 or 4 Gavin turns, run them on the same model, and compare prompt size and replies side by side.
- Work is split into small issues, one PR each.

- **Alternatives rejected:** Keep one GM prompt that holds state, history and rules. Let the scene AI decide events or add new entities.
- **Link to issue/PR:** [PR #839](https://github.com/whyse-ab/ex-tales-forge/pull/839); issues [#840](https://github.com/whyse-ab/ex-tales-forge/issues/840), [#841](https://github.com/whyse-ab/ex-tales-forge/issues/841), [#842](https://github.com/whyse-ab/ex-tales-forge/issues/842)
