# Compare page flags prices against offers

- **Date:** 2026-12-29
- **Decision:** The admin compare page has a Fact check column. Pure code checks each sentence that states a price against the offers of both characters in the conversation's stored setups. A sentence matches an offer by its name or a key word of its name or id. The column shows before the pick.
- **Why:** A reviewer sees a price that differs from an offer at once. The stored setups keep the prices of the conversation when it ran, also after later adventure edits. The check reads only sentences with a price cue. The flags reveal no setup.
- **Alternatives rejected:** An AI call to check prices. Reading the current offers from the adventure. Checking prices that span two sentences. Storing fact-check results.
- **Link to issue/PR:** [Issue #1344](https://github.com/whyse-ab/ex-tales-forge/issues/1344)
