# Module names say what the thing is in the game

- **Date:** 2026-12-14, Fredrik's naming rule, first applied in issue 903
- **Status:** accepted
- **Builds on:** [0013, Fewer files: small modules join their siblings](0013-fewer-files.md), [0014, Health check follows module renames](0014-health-check-renames.md)

## Decision

- A module name says what the thing is in the game. It does not say how the code works.
- Do not use vague names such as `Run`, `Processor`, `Handler`, `Structs`, `Rows`, `Store`, `Adapters` or `Signals`.
- Two modules that are near-duplicates get merged into one module. The merged module takes the name that says more about the game.
- Every rename goes into the rename map of `mix health.check` (`Mix.Tasks.Health.Check.Renames`). A merged module is renamed to the module it joins.
- A merge counts toward fewer files (decision 0013).

## Example

`TalesForge.Characters.Levers` held the OCEAN traits, the Maslow level and the concerns of a character. "Levers" is the mechanism. These things are the character's mind, so the module is now `TalesForge.Characters.Psyche`.

## Why

A reader finds a module by the game word that they know. A name like `Rows` or `Signals` tells the reader how the data is kept or sent. It does not tell what the data is. Fredrik liked `Psyche` and asked for a naming pass over all modules (2026-12-14).

## Link to issue/PR

Issue 903.

2026-12-14: the Turn area is now Game (`TalesForge.Game`, `lib/ex_tales_forge/game/`), see 0024.
