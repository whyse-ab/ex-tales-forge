# Live goods play on the fact ledger only

- **Date:** 2026-12-14, Bobby, issue 920
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 920)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md), [0026, An NPC offer is a command](0026-npc-offer-is-a-command.md), [0027, Slash autocomplete](0027-slash-autocomplete-player.md)

## Decision

- Free text goes to Jev first. When Jev picks a ledger command, the ledger plays it and no turn runs. Other text plays a normal turn.
- A goods action that reaches the turn (a buy, sell, give, drop or pick up with no ledger command, a haggle, a bundle) is refused and recorded as a `ledger.refusal`. Coins that the rules charge (spend, wage, training fee, a world price) are booked on the ledger.
- `/buy` and `/offer` with no number mean one. `/sell`, `/drop` and `/give` with no number mean the whole stack (as in issue 922).
- The starting facts are written once per character: when the session starts, and at the start of the first turn after an NPC joins.
- When the player speaks to an NPC that has stock, the NPC speaks through the ledger talk. An offer that the engine accepts is open, and the NPC's line is added to the narration.
- A ledger command uses its own ledger tick. It does not move the world clock or the front clocks.

## Why

Issue 920 asks for one path for goods, with no flag and no old trade path. A buy of one is what a player means by "I buy a stew"; a sale or a drop with no number is "all of it" in issue 922. The world clock is the turn's clock; a ledger command is not a turn, so it moves only the ledger tick.
