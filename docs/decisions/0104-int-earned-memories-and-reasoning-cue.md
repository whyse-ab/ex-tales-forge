# INT matters: earned memories and a reasoning cue

- **Date:** 2026-12-22, Bobby, issue 1173
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1173)

## Decision

- The chronicle is the one source of the memories of the player character. The Character tab reads the `memory` facts from the chronicle.
- The engine books an earned `memory` fact in Elixir, with no AI call, when the player character picks up an item, gets a lead from a character, meets a character, gives coin or an item, makes a deal, or sees a front advance (a front move with a public fact; a hidden move books no memory). Each earned memory has a stable key, so the same event books one memory only. Code writes the title and the text in plain English.
- The active window is every starting memory and the newest `max(8, INT)` earned memories. The chronicle keeps all memory facts.
- The fixed part of the GM prompt has the starting memories and one reasoning cue that Elixir selects from the INT score (11 or less: physical facts only; 12–13: one inner observation; 14–15: also a "why" question; 16 or more: also an open question about motive or who benefits). The earned memories are in the per-turn part.

## Why

- Zero authoring work first: one cue for each INT band, and no table for each item or place.
- Questions, not spoilers: the cue never names a suspect and never solves the mystery.
- Free tells, never hard gates: a character with low INT still finds every clue and carries every item.
- Prompt caching stays: the starting memories and the static INT cue are in the fixed prefix; the earned memories change each turn, so they are in the per-turn section.
- The words follow `docs/vocabulary.md`: character, place, inventory, coin, game, turn, chronicle, fact.

## Alternatives rejected

- An LLM summary of each turn or scene into memories: an extra AI call and less confidence in the result.
- Memory text that changes with INT: more prose to write and test.
- A memory for every front move: a hidden move would tell the player what the character cannot know.
