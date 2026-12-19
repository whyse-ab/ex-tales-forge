# 0081, Prices are copper in code and said in the fewest coins, and a buy that names an open offer settles it

- **Date:** 2026-12-19
- **Decision:**
  - Prices are integers in copper everywhere in code. `TalesForge.World.money/1` is the one formatter of a price. It always uses the fewest coins: 30 copper is "3 silver", and 512 copper is "1 gold 1 silver 2 copper" (Fredrik, 2026-12-19).
  - A `/buy` from the seller of an open offer that names the offered item, or names no stocked item ("the room for the night"), settles that offer. `/accept` and this buy use one settle path (`Commands.Accept.settle/3`). There is no parallel buy logic.
  - The narration checks read coin words only. They format no price.
- **Why:** The player sees one way to say each price, in every trade line and prompt. The player can buy a quoted item in natural words, and the buy books the quoted price.
- **Alternatives rejected:**
  - Raw copper amounts in trade lines ("30 copper").
  - A second buy path for offers.
- **Link to issue/PR:** #1084 (also #1078, #1080)
