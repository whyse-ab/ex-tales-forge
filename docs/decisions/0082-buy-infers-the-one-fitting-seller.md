# 0082, A buy with no seller named goes to the one person here who fits

- **Date:** 2026-12-19, Bobby, issue 1094
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1094)
- **Decision:**
  - A `/buy` with no "from <person>" goes to the one person here who stocks the item. When nobody here stocks it, it goes to the one person here who trades.
  - In all other cases the engine asks "from whom", and the question lists the people here who stock the item.
  - The prompt blocks show stock prices in the fewest coins (`TalesForge.World.money/1`, decision 0081). The GM never sees raw copper.
- **Why:** In the Valley Inn, "Buy an ale" buys from Brenna with no extra question. Brenna says "3 silver", not "thirty copper".
- **Alternatives rejected:**
  - Always ask for the seller.
  - Pick a seller when more than one person fits.
- **Link to issue/PR:** #1094 (builds on 0081)
