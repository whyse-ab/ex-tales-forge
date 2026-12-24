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

## PR 2 choices (issue 1235)

- **Gut-reaction tag set:** `evidence`, `public_pressure`, `threat`, `appeal_to_trust`, `polite_inquiry`, `bluff`, `neutral`. `Mind.move` has an optional `:gut` field, and `Mind` uses it only when it is in this set. `Mind` stays pure.
- **Where the call runs:** only `TalesForge.Game.CharacterVoice.MindStep.for_turn/3`, and only on its two addressed clauses (the listener of an addressed `/say` or `/ask`, or a direct speak target at the place). Ambient turns make no call. The call goes through `TalesForge.AI.Jev.pick/3` with one question, `max_retries: 0` and one `ai_calls` row (purpose `gut_reaction`). The question text and option labels live in `game` (`TalesForge.Game.CharacterVoice.MindStep.GutReaction`), not in `ai` (decision 0017). The input is the player's words, the character's last reply when there is one, and the evidence items and witnesses of the mind step.
- **Tag-to-kind map:** `threat` -> `:hostile`; `evidence` -> `:pressure`, or `:exposed` when a posture witness and a posture evidence item are present; `public_pressure` -> `:pressure`, or `:exposed` when a witness is present; `bluff` -> `:pressure`, and it never counts as evidence; `appeal_to_trust` -> `:helpful`; `polite_inquiry` -> `:polite`; `neutral` -> `:neutral`.
- **Structured-facts floor:** `Mind` first finds the move kind from the structured facts. When the facts give `:pressure`, `:exposed` or `:hostile`, a softer tag never lowers it. A tag can raise a softer facts move, for example a polite addressed turn to `:pressure` on a `bluff` tag. An `evidence` tag with no posture evidence item counts as pressure, not as hard evidence.
- **Timeout and fallback:** the gut-reaction call uses the short receive timeout of `INTENT_JEV_TIMEOUT_MS` (default 1500 ms), not the 15 000 ms default of the pick. `Pick.pick/3` takes an optional `:receive_timeout`. When the global Jev switch INTENT_JEV is off, Jev is not configured, the gate refuses, the call times out or errors (including 403), or the answer is `none` or outside the set, the move is exactly the PR 1 structured-facts move. The turn never fails.
- **Starting strategy:** the posture's `strategy` is the starting strategy of that posture, not the answer for every turn. The PR 1 clause that returned the posture strategy on every turn is removed.
- **Pressure count:** `characters.runtime["mind_pressure"]` rises by one on each new `:pressure`, `:exposed` or `:hostile` turn and resets to zero on a `:polite` or `:helpful` turn. `Mind.Store` writes it in the same idempotent write as posture, strategy and `mind_turn`, so the same turn number never raises it twice.
- **Ladders:** with pressure, the strategy steps up one rung at a time with the pressure count (pressure 1: the start; pressure 2: the middle rung; pressure 3 or more: the top rung) and never steps back down while pressure continues:
  - private, low trust (`deny` start): `deny` -> `obfuscate` -> `threaten_quietly`, or `leave` when trust is `-0.6` or lower
  - public, low trust (`deflect` start): `deflect` -> `stall` -> `threaten_quietly`, or `leave` when trust is `-0.6` or lower
  - trusted (`bargain` start, or the last strategy was `bargain`): `bargain` stays `bargain` and never steps down into denial
  - a polite or helpful turn eases off to `test`, `stall` or `bargain`
- **Confess gate:** `confess` comes only from a posture whose starting strategy is `confess` (exposed before a witness at high trust). Pressure, a bluff, fishing or a jailbreak never reaches `confess`.
- **Varied tells:** the tail (`## Your mind right now`) asks the character not to repeat the physical tell from its last reply, and to use another cue from `## Tells` or plain stillness. The static `## You` prefix stays byte-identical between turns.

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
- Issue #1235
