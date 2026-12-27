# Searching reveals hidden things through Observe

- **Date:** 2026-12-27, Bobby, issue 1305
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1305)
- **Builds on:** [0060, Out-of-sight things are hidden until revealed](0060-out-of-sight-things-are-hidden-until-revealed.md), [0138, Epistemic Chronicle primitives: Observe and Tell](0138-epistemic-primitives.md)

## Decision

- `Chronicle.Observe` reads the `hidden` and `revealed` facts of `Containers.Sight`. A search is a contested `Observe`.
- A `hidden` fact can carry an optional hiding `spot` and an optional `difficulty`. A missing difficulty is 2. The `containers` lines of a place keep their format, so Valley Inn keeps its lines and its two hidden containers use the default difficulty and have no spot.
- A broad search rolls one `insight` check and books a `check` fact with the place and `search: broad`. A later broad search by the same character in the same place books no roll and says the character finds nothing new.
- Free text is a targeted search when it has a word that names where or how the character looks, such as "behind" or "under". Other free text is a broad search. A slash `/search` with words is targeted.
- A targeted search whose words share a content word with a hiding spot reveals that thing directly. `counter` and `bar` are the same word. A targeted search with no match rolls with a bonus of 2.
- A successful roll reveals every hidden thing in the place that the character has yet to see.
- The `check` fact names the place, never a hidden thing. A search that finds nothing books `outcome: failure`, so the narrator input reads the same for a failed search and for a place with nothing hidden.
- `/look` leaves a hidden loose item on the ground out of sight, as it does for a hidden container.

## Why

- Issue [#1305](https://github.com/whyse-ab/ex-tales-forge/issues/1305) asks for player search on the existing hidden and revealed facts, with Option 1 of decision 0138.

## Link to issue/PR

- Issue #1305
