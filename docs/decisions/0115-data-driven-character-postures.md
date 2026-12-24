# Data-driven character postures from live Chronicle facts

- **Date:** 2026-12-24, Bobby, issue 1224
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1224)

## Decision

- A character definition can have an optional `postures` list. Each posture has an `id`, a `when` map of conditions, a `maslow` level, 1–3 `concerns` and a `stance` sentence.
- `TalesForge.Characters.Postures.pick/2` checks the conditions in Elixir against live Chronicle facts (items in the scene, items the player shows, witnesses at the place, trust). It picks the first posture whose conditions hold. When no posture holds, it uses the character's own `maslow` and `concerns`.
- `TalesForge.Characters.Sheet` puts the active posture's `maslow`, `concerns` and `stance` in the CharacterVoice prompt. A matched posture also replaces the stored concern focus with its first concern focus.
- A malformed `postures` list or an invalid `maslow` fails at load time with an error that names the file.
- Aldo of Brennick has four postures: exposed before Marit or Elin (trust 2 or more: confess; lower trust: deflect and look for a way out), and confronted privately (trust 1 or more: bargain; trust 0: hold a tight cover and invent no witnesses).

## Why

- Picking a posture from structured facts is a deterministic check, so Elixir does it with confidence and with no extra LLM call.
- The postures live in the character JSON, so `lib/` stays free of genre and character data. Other characters can adopt postures with data only.
- One character and two `mix character.talk` scenes show if moving agendas make a character react to play before we change the rest of the characters.

## Alternatives rejected

- Asking the LLM to choose the posture, which adds a call and gives a result that can change between runs.
- Writing Aldo's posture rules in Elixir code, which ties the engine to one character.

## Link to issue/PR

- Issue #1224
