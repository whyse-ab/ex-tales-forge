# The engine is an old-school MUD; AI is for player delight

- **Date:** 2026-12-14, Fredrik and Case
- **Status:** accepted (Fredrik, in chat, 2026-12-14)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md), [0026, An NPC offer is a typed command](0026-npc-offer-is-a-command.md)

## Decision

- The game engine is an old-school MUD: places, items, characters, typed commands, rules and dice. The engine decides every outcome and books it as facts in the ledger.
- AI never decides game state. It is used where players feel it: images, vivid conversation, interesting characters, and narration of the facts. Jev only turns free text into commands.
- We keep our own engine. No MUD framework is adopted as a dependency; we borrow designs instead. First borrowed design: allowed commands as merged layers with add, replace and remove modes, after Evennia's command sets (issue 899).

## Why

Fredrik, 2026-12-14: treat the engine as an old-school MUD and use AI for player delight. Rules make the world fair and consistent; AI makes it feel alive. That split is also what players would pay for.

A review of MUD engines (2026-12-14) found no maintained Elixir engine that fits the fact ledger and LiveView: Kalevala's only release is from 2020 and it keeps state in processes, ExVenture is archived. Evennia (Python, active) and Kalevala are design references.

## Later ideas from that review

Each is its own issue if wanted: refusals with a reason and votes from places and items; items that carry their own verbs; NPC facts that expire and delayed NPC moves; per-viewer naming (a stranger is described until her name is learned); stages computed on read for restocks and spoiling; barter acceptances reset when an offer changes; tagged prose that renders names and items as clickable commands; crafting recipes where ingredients are used up and tools are kept.
