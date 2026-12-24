# Character mind loop

- **Date:** 2026-12-24, Bobby, issue 1231
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1231)

## Decision

Give every character one mind loop across three PRs:

- **PR 1 (issue 1231):** one pure Elixir step, `TalesForge.Characters.Mind.step/2`, updates bounded trust, mood and posture and picks one strategy with deterministic rules.
- **PR 2:** Jev tags what the player's move did to the character (the surprise), and `Mind` maps that tag to the strategy.
- **PR 3:** the full turn trace in `mix character.talk`, scripted pressure, witness and secret fixtures, and a one-line player memory note on large trust shifts.

Rules for the mind loop:

- `CharacterVoice` only plays the chosen strategy in the character's voice. Static backstory, `## Secret`, `## Tells` and `## When pressed` stay in the cached prefix (`## You`). Dynamic mood, trust, posture, stance and strategy sit at the tail (`## Your mind right now`), right before `## This turn`, so the static prefix stays byte-identical between turns.
- `## Secret`, `## Tells` and `## When pressed` belong only to the character's own `CharacterVoice` prompt. They never reach the player-facing character view (`TalesForgeWeb.PlayLive.CharacterView`, `TalesForgeWeb.PlayCharacterView`) or the GM's view of present people (`TalesForge.Characters.Roster.Seen`).
- Trust is stored in the existing `character_memories` row (`kind: "relationship"`) through `TalesForge.Characters.Memory.Relationships`, clamped to `-1.0..1.0`. Trust drops sharply on hostile or pressure moves and recovers slowly on polite or helpful moves.
- State updates are idempotent per turn number: `characters.runtime` records the last posture id, the last strategy and the last applied turn number (`mind_turn`). Applying the same turn number again changes nothing.
- Closed set of strategies: `deny`, `deflect`, `obfuscate`, `stall`, `test`, `threaten_quietly`, `bargain`, `confess`, `leave`.
- Closed set of mood words written to `characters.mood`: `calm`, `warm`, `guarded`, `tense`, `cornered`, `angry`, `resigned`.
- Rescaled Aldo of Brennick trust thresholds in `priv/adventures/tin_valley/npcs/aldo_of_brennick.json` (within `-1.0..1.0`, evaluated in order):
  - `exposed_publicly_trusted`: `min_trust: 0.6` (exposed before Marit or Elin with high trust: `confess`)
  - `exposed_publicly_cornered`: `max_trust: 0.6` (exposed before Marit or Elin below `0.6`: `deflect`)
  - `confronted_privately_trusted`: `min_trust: 0.3` (confronted privately at `0.3` or higher: `bargain`)
  - `confronted_privately_guarded`: `max_trust: 0.3` (confronted privately below `0.3`, including `0.0` and lower: `deny`)
- Tells show in prose and body language only. There are no UI meters, numbers or "trust -10" messages.

## Why

- One pure step gives confidence that trust, mood, posture and strategy change in one place and stay testable without LLM calls.
- Keeping static identity, backstory, secret and tells in the prefix lets prompt caching reuse the prefix across turns even when mood, posture or strategy change.
- Rescaling Aldo's thresholds into `-1.0..1.0` makes all four postures reachable under bounded trust.
- Removing the one-way `{:warm, 0.05}` bump in `OnPlayerTalked` stops insults and pressure from warming a character.

## Alternatives rejected

- Keeping separate posture picking in `Postures.levers/2` and warming in `OnPlayerTalked`, which splits one mind across two paths.
- Putting mood, trust and strategy inside `## You`, which invalidates the cached prompt prefix on every turn.
- Exposing numeric trust or mood bars in the UI, which breaks grounded story prose.

## Link to issue/PR

- Issue #1231
