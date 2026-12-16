# An NPC offer is a typed command

- **Date:** 2026-12-14, Bobby, spike issue 915
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 915)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md)
- **Changed by:** [0053, Asking a trader's price opens a real offer](0053-price-question-opens-an-offer.md): the engine opens a seller's offer from a price question, and an NPC line read as `/offer` no longer opens it.

## Decision

- Jev reads an NPC line into the typed command `/offer <item>`. It goes to the engine on the same path as a player command.
- The engine accepts an offer when the NPC has the item in stock and has a price for it. It records an `offer` fact at that price. Nothing moves. Like every accepted command, it uses one tick.
- The engine refuses an offer of stock that the NPC does not have. It records a refusal. Nothing moves and no tick is used.
- After a refusal the NPC speaks again one time, with the refusal reason in its prompt, and corrects itself in character. When the second line is refused too, the NPC says nothing.
- Jev picks from every command that the actor can name, also commands that the engine refuses. So the engine decides, and Jev only reads the words.

## Why

Decision 0025 asks that players and NPCs use one path, and that a refused NPC proposal is regenerated or corrected in character. A command keeps the offer checkable with the same engine code as a player's `/buy`.
