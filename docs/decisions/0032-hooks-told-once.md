# An NPC offers each hook once, and the ledger records it

- **Date:** 2026-12-14, Bobby, issue 899
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 899)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md), [0026, An NPC offer is a command](0026-npc-offer-is-a-command.md), [0001, Agendas, not a main arc](0001-agendas-not-main-arc.md)

## Decision

- A hook is world data with a stable id, its text and its names (tin_valley: `osric_nest`, known by Brenna). A pack hook is `{"id": ..., "names": [...], "text": ...}`.
- The adventure start books one `hook` fact per hook and one `knows_hook` fact per character that knows it.
- Offering a hook is the NPC move `offer_lead <hook>`. Jev reads the turn's reply into commands, as it reads NPC offer lines. When the engine accepts `offer_lead`, it books `hook.offered` (character, hook, NPC). The engine writes this fact.
- The allowed commands are one merge of layers by priority: base, place, visible things and NPCs, then state layers from facts. A layer adds, replaces or removes commands. "Already offered" is a remove layer that takes `offer_lead <hook>` away for that character. Players and NPCs use the same merge. Slash autocomplete and the NPC's allowed moves read the merged result.
- After the offer, the move and the hook text leave that NPC's part of the prompt for that character.
- `/ask <npc> about <hook or name>` plays a turn. The hook text goes into that NPC's context for that one turn, and no fact is booked. When the NPC does not know the hook, the engine books a `ledger.refusal`, and the NPC says so in character.
- `/leads` lists the hooks the character was offered, read from the `hook.offered` facts.
- The task rule that asked for a lead by the second turn is gone. The Osric line is gone from the tin_valley situation lines.
- `Ledger.Start` builds buy, serve and hook facts from the character definition for every character.

## Why

Session c1b90ed0 (2026-12-10): Brenna pitched Osric in 4 of 4 replies. Hook state is ledger facts, and an offer is a typed NPC move, so the engine knows what was offered. Code reads no hook from the prose.
