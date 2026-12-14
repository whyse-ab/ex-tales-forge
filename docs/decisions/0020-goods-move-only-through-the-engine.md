# Goods move only through the engine: one seller rule, gifts are 0c trades

- **Date:** 2026-12-10 (issue #847, assigned by Fredrik)
- **Decision:**
  - One rule names the trader of a buy or a sale: `Inventory.seller/2`. The buy step and `Board` both use it. A target or `npc_id` that is a present trader is the trader. Else, for a buy, the trader is the present seller with the item in stock. A buy target that is an item id names the item, not the trader.
  - Goods and coins change hands only in a trade that the engine books. A gift is a trade at 0c that the engine books. Nothing is free by default. With no booked trade, the GM can offer an item in words, but it does not hand the item over.
  - A buy that the player already paid for is not booked twice (`TalesForge.Turn.Trade.Served`). A booked buy leaves `last_buy` (item and tick) in the world. A later buy is refused when Jev named no item, the words named that item, it is at most 4 ticks (1 hour) later, and the words are a payment ("Here is for the stew"), not an order ("I buy a mug", "another stew"). The player is told nothing more is owed. A price the GM quotes ("Five copper for the stew") is not a coin mismatch in the prose check.
  - The prose check logs goods that the prose hands over on a turn with no trade and no gift. It only logs. The fail-closed reply guard is #833.
- **Why:** In session c1b90ed0 (2026-12-10), Jev put the item in the target (`target: "stew_bowl"`). The buy step read it as the trader and refused the buy, but `Board` found the seller. The GM then served a stew that nobody paid for, and gave a free mug on turn 1. The server owns money and items ([0009](0009-engine-decides-ais-speak.md)).
- **Alternatives rejected:** Two copies of the seller rule (they disagreed). A separate gift system (not needed now: a 0c trade is a gift). Replacing the GM reply on a mismatch (that is #833).
- **Link to issue/PR:** [#847](https://github.com/whyse-ab/ex-tales-forge/issues/847)
