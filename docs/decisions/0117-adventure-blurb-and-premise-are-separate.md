# Adventure blurb and premise are separate

- **Date:** 2026-12-24, Bobby, issue 1234
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1234)

## Decision

Keep the player-facing adventure copy (`blurb`) and the brief for the character-creation GM (`premise`) as separate inputs in the `adventure.md` frontmatter of each pack.

- `TalesForge.World.Adventures` reads the optional `premise` into its struct. An adventure with no `premise` has `premise: nil`.
- `TalesForge.Characters.Creation.Conversation.Prompt.system/1` writes the opening premise from `adventure.premise`.
- There is no fallback from `premise` to `blurb`. An adventure with no `premise` gets no opening-premise lines in the GM prompt.
- The `tin_valley` premise tells how the character arrives (Elin Harrow hired you last in Ferrow) and keeps the Guild plot out of character creation.

## Why

- Copy edits to cards or pages with Slick change only what the player reads. They leave the GM prompt and the prompt tests as they are.
- With no fallback, the two texts stay independent for good.
- The GM needs to know how the character arrives, so the backstory fits the opening. The player-facing blurb serves the card, and the two needs differ.

## Alternatives rejected

- Keep the `blurb` in the GM prompt, which lets a copy edit change the GM prompt and break prompt tests.
- Fall back to the `blurb` when the `premise` is missing, which brings the link back.

## Link to issue/PR

- Issue #1234
