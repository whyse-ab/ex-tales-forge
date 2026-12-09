# Quoted orders count

- **Date:** 2026-12-09 (Fredrik)
- **Decision:** Quoted orders count. Saying an order is ordering. When the words outside the quotes name no goods of the seller's stock, the quoted words name the goods (buying, selling, offers). Unquoted words win. A line whose unquoted part is only a speech tag with no goods verb ("I say", "I tell her", "I whisper") stays talk. Combat and other actions still read only the words outside the quotes.
- **Why:** In a role-playing game, a player orders by saying the order. Prod session `c99e15c0`, turn 2: the order was in quotes, so it named no items and the turn asked the player to clarify.
- **Alternatives rejected:** Read quoted words for all actions. Keep goods outside quotes only.
- **Link to issue/PR:** [#831](https://github.com/whyse-ab/ex-tales-forge/issues/831)
