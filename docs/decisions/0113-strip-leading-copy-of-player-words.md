# Start a character's reply with its reaction, not a copy of the player's words

- **Date:** 2026-12-23, Bobby, issue 1215
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1215)

## Decision

- Add a plain rule to `priv/prompts/npc_actor_system.txt`: react, do not restate, and start with your own reaction or reply.
- Remove a leading word-for-word copy of this turn's player words in Elixir (`TalesForge.Game.Prose.strip_leading_copy/2`), comparing without regard to letter case, straight or curly quote style, extra spaces, or optional wrapping quotes. When nothing remains after the copy, keep the reply unchanged.
- Apply this cleanup to both character and GM replies in `TalesForge.Game.Gm.narrate/1` before `Records.Persist` stores the turn, and hold back streamed text while it is still a prefix of a leading copy so the copy never flashes on screen.
- Replace in place, with no feature flags or parallel paths.

## Why

- Finding and removing a word-for-word copy is a text comparison, so Elixir does it reliably while the prompt rule lowers how often the model copies.
- Removing only a leading copy of the whole player input keeps short, deliberate dialogue echoes intact.

## Alternatives rejected

- Relying on the prompt rule alone without Elixir cleanup.
- Stripping partial or paraphrased echoes, which would remove natural dialogue.

## Link to issue/PR

- Issue #1215
