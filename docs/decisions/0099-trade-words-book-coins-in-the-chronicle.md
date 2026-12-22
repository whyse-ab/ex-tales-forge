# 0099, Trade words in a /say book coins and items in the Chronicle

- **Date:** 2026-12-22
- **Decision:**
  - A character sheet has one "inventory": the items that the character carries and the items that it sells, each with its price in the fewest coins. There is no separate "stock" list.
  - Trade words with no question in a `/say` to a seller are read in Elixir: "Show me the short sword" opens an offer, "I'll take the short sword" buys, and "Here's six silver for it" pays the open offer or gives the coins, also to a character who sells nothing. A question never books coins. A buy and a payment use the one settle path (`Commands.Accept`, decision 0081).
  - All amounts are copper in code and are said with `World.money/1`.
  - The narration guard flags prose that hands coins over ("pocketing the coin", "slides the coin across") on a turn that booked no coins.
- **Why:** The trader never denies an item that it just quoted, and a narrated payment moves the coins or is not narrated.
- **Alternatives rejected:**
  - An LLM that reads the trade words or does coin math.
  - A second trade path beside the price question.
- **Link to issue/PR:** #1145 (#1138, #983)
