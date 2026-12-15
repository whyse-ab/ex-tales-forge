# The facts-first record is the Chronicle

- **Date:** 2026-12-15, Bobby, issue 948
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 948)

## Decision

- The facts-first, append-only record of decision 0025 is the **Chronicle**: the record of what happened in the world, refusals included.
- The modules are `TalesForge.Game.Chronicle` and its submodules, in `lib/ex_tales_forge/game/chronicle/`. Functions, atoms, config keys and comments use the same name.
- The stored kinds are `chronicle.fact` and `chronicle.refusal`. The append-only trigger protects these kinds. The old `ledger.*` rows are deleted, so old saves start with an empty chronicle.
- Names say what the thing is in the game, not accounting or code terms (Fredrik, 2026-12-14).
- The adventure Crossroads Ledger and the story's missing ledger keep their name. They are a book in the world.
- Older decision files, old migrations and `docs/decisions.md` keep their wording.

## Why

- "Ledger" is an accounting term. The record holds the places, moves, hooks and goods of the world, so "chronicle" says what it is.
- Hobby mode: no aliases and no reading of the old kinds. One name in the code.
