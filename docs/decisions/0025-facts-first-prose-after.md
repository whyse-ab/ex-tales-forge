# Facts first, prose after

- **Date:** 2026-12-14, Fredrik
- **Status:** accepted

## Decision

Like a human GM, who checks stealth against alertness, rolls, interprets the result and only then describes it, the engine decides and the LLM describes.

1. The engine owns world state as facts in an append-only ledger, held by one process per world and persisted to Postgres. Inventory and purse are derived from the facts.
2. Every action, by a player or an NPC, becomes a typed command (verb plus object references resolved against what the actor perceives).
3. Jev turns free text into typed commands, for player and NPC lines alike, on the same path.
4. The engine checks feasibility, rolls with Game.Rolls when needed, and records the outcome as facts, refusals and failures included.
5. The LLM only narrates resolved facts and what the character perceives. Nothing is ever parsed from prose back into state. Flavour in the prose (a flower pot falling) never becomes state; if a consequence matters (the guards are alerted), the engine records it as a fact.
6. NPC prompts get the NPC's allowed moves (real stock and prices). A refused NPC proposal is regenerated or corrected in character.
7. Players can type slash commands directly; suggestions come only from the engine's allowed commands and perceived targets. Free text stays the main way to play; slash commands are the fast path.

## Why

This follows existing rules: the call-type rule (Elixir for structured to structured, Jev for unstructured to structured, LLM for prose), the GM never gets the grid, a refused move uses no tick, and the GM only offers goods that exist. It also fits decision 0009 (the engine decides, the AIs speak) and decision 0020 (goods move only through the engine).

## Alternatives rejected

- One GenServer per character, for now: it turns a trade into a transaction across two processes. It is only worth it if NPCs act on their own clock.
- Asking the LLM for structured output.
