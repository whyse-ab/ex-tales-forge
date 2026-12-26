# Ground replies in stored talk only

- **Date:** 2026-12-26, Bobby, issue 1096
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1096)

## Decision

- What a character "said" is grounded in the stored replies only, in both the character voice prompt (`TalesForge.Game.CharacterVoice.Talk`) and the GM prompt (`TalesForge.Game.Context.RecentTurns`).
- After the recent talk or recent exchange, the prompt states that these replies are everything the character has said to the player so far; if the player refers to someone or something said earlier that is not in them, the character says it has not named it yet.
- Before any earlier talk or turn exists, both prompts still carry a short version of that grounding line so turn 1 has the same boundary.

## Why

- When a player referred to "the first person you just mentioned" after a reply that named nobody, the model invented a name from the character's private leads or background (in #1079, "Osric Vane").
- Grounding the model explicitly in the stored replies keeps what the character knows separate from what the character has already spoken aloud.

## Alternatives rejected

- Hide leads, secrets or background until asked. Characters still need their knowledge to answer questions in voice.
- Add chronicle story rows to the recent exchange. Spoken replies belong in stored talk and turn rows only.

## Link to issue/PR

- Issue #1096
- Refs #1079
