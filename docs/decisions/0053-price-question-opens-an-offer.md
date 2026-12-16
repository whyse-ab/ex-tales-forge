# Asking a trader's price opens a real offer

- **Date:** 2026-12-16, Bobby, issue 989
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 989)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md), [0046, /say is a core verb](0046-say-is-a-core-verb.md)
- **Changes:** [0026, An NPC offer is a typed command](0026-npc-offer-is-a-command.md)

## Decision

- A `/say` to a person who sells goods can be a price question. The listener of the `said` fact is the seller. The engine does not pick a seller by role, by the intent label, or by who sells the item.
- Elixir reads the words (`TalesForge.Game.Chronicle.Commands.PriceQuestion`). No LLM decides the reply.
- A question that names one item of the seller's wares opens an offer. The `/say` books the `said` fact, then an `offer` fact from the seller to the speaker: one item, at the stock price (`Facts.price/3`). Nothing moves. The command uses one tick.
- A question about trade that names no ware, or more than one, opens no offer. The seller tells the wares and prices (`Facts.wares/2`). Nothing moves until the player names an item.
- The GM gets the open offer, or the wares and prices, as facts in the seller's context (`trade`). The narration guard replaces a narration that quotes another price, tells a payment, or hands over goods. The replacement line is the offer, or the wares and prices.
- The open offer works as every offer: "ok", "yes" or `/accept` buys it, and "no", "nah" or `/decline` turns it down (`Talk.Read.answer/3`).
- The NPC-line offer of 0026 is removed: the turn step `NpcOffer.follow`, `NpcOffer.Line` and `Talk.Npc`. There is one path to a seller's offer. The `/offer` command and its checks stay.

## Why

- Gentry tested playtest at `86cd101`: price questions opened no offer, the prices changed from one question to the next, and the story told payments with no coins moved (#983, #984, #985). This broke 0025: the engine decides the facts, and the GM only narrates them.
- The old offer needed the intent label and two model calls. A price from the stock facts is the same price each time.
- Fredrik, 2026-12-16: asking a trader's price opens a real offer; the story never moves coins on its own.
- Issue [#989](https://github.com/whyse-ab/ex-tales-forge/issues/989).
