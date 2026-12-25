# Witness interjection: one present character steps in when the player pushes another hard

- **Date:** 2026-12-25, Bobby, issue 1257
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1257)

## Decision

When the player pushes the addressed character hard in front of others, deterministic Elixir lets exactly one present witness step in with one short line in the same reply. This continues the character mind loop ([0116, Character mind loop](0116-character-mind-loop.md)) and follows real leave ([0119, Real leave](0119-real-leave.md)): in-scene initiative comes first, and off-screen consequence moves come later.

- **Witnesses:** the mind step's `deltas.witnesses`, the other characters the addressed character perceives at its place, by slug, without the player. A witness whose `characters.vitality` is `dead` is dropped. With no witness left, nothing happens.
- **Trigger:** the turn is high-tension when, for the addressed character, `deltas.trust_delta <= -0.15`, or `deltas.pressure >= 2`, or `deltas.strategy` is `leave` or `threaten_quietly`, or `deltas.mood` is `cornered` or `angry`, or `deltas.roll` is a social roll with outcome `success` or `failure`. A failed social roll alone on a neutral move (`trust_delta` -0.05) and a `partial_success` alone do not count.
- **Pick:** from the witnesses not on cooldown, a host of the place (`default_location_id` is the current place) comes first, then higher `extraversion` from the character definition's OCEAN, then the slug in alphabetical order.
- **Cooldown:** a witness that stepped in on turn N does not step in on turn N+1. The turn is stored on the witness's own `characters.runtime` as `"interjected_turn"`, written at persist next to the mind deltas (`Records.Persist.MindObservation`), only when the turn commits. A witness whose `"interjected_turn"` equals this turn number is still eligible, so computing the same turn number again picks the same witness.
- **Before the reply:** `Prompt.build/1` computes the pick after `MindStep.for_turn/3` and carries it on the mind step as `interjection`: the witness slug and name, or `:cooldown` when the trigger fired and every witness was on cooldown. `Prompt.build/1` writes nothing.
- **Reply:** `CharacterVoice` adds a "## Someone steps in" section right after "## Your mind right now" (after the leave line, when there is one) and before "## This turn". It is an explicit per-turn allowance for one sentence from the named witness, because `CharacterVoice` plays one person. The static "## You" prefix and `character_voice_system.txt` stay byte-identical. On a social roll turn the GM writes the reply, so a per-turn GM section next to the leave section gives the GM the same fact. The GM prompt stays the same on turns with no interjection.
- **Trace:** `mix character.talk` prints one line, for example `interjection: marit_harrow`, or `interjection: none (cooldown)`. It prints nothing extra when the trigger did not fire.
- Zero extra LLM or Jev calls, and no new authored fields.

## Why

- Characters in a place should not sit silent while the player pushes another character hard.
- The cue is one line in the dynamic per-turn part of the reply call that already runs, so the cached prefix stays byte-identical.

## Known edges

- At the Valley Inn, Marit, Brenna Holt, Elin, Aldo and Ness all have `default_location_id` `valley_inn`, so "host" does not single out one of them. When Brenna is present she wins on extraversion (8) over Marit (5). If playtest shows the wrong person stepping in, the next tuning is the tie-break, not new authored fields.
- The model may skip or overdo the witness line. The trace shows when the cue was given, so Gentry can check the replies on playtest.
- The interjection is not booked on the chronicle, because the witness's words exist only in the reply. If later initiative or violence needs to know who stepped in, book a fact then.
- The cue names the witness instead of using "she" or "he", because the Tin Valley character definitions carry no sex or pronouns.

## Link to issue/PR

- Issue #1257
- Decision [0116, Character mind loop](0116-character-mind-loop.md)
- Decision [0119, Real leave](0119-real-leave.md)
