# A plain yes or an oath closes a character's stated terms

- **Date:** 2026-12-27, Bobby, issue 1310
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1310)

## Decision

- An oath to stated terms is the same agreement as accepting stated terms (0135). There is no separate oath mechanic. It moves no coins or items, and it needs no skill roll.
- A plain yes or oath closes the terms: "I agree", "we agree", "agreed", "I accept", "I swear", "deal", or a repeat of the oath or terms the character asked for. The character does not require one exact formula. The negation guards and the counter-offer guard stay. A repeat closes the terms only when every clause of the player's words is a statement that says the terms, or says yes or an oath. An echo that asks a question or complains, such as "Three silver a week? Is that all?", closes nothing.
- The terms come from the newest earlier reply of the listener to this player that states terms or asks for an oath. A reply that the narration guard replaced states no terms, so the search goes back through the earlier replies. The check does not use `gm_text`, which is not stored.
- Suspicion tuning is text first, in the character voice prompt and in Marit's sheet. Trust numbers change only if a boundary test shows the text is not enough.

## Why

- In the playtests of 26-27 Dec, a thief tried to swear to Marit many times, and no `agreed` fact was booked, because the acceptance words were narrow and a replaced reply hid the terms.

## Alternatives rejected

- Store the GM's own text on the turn row. The look back through stored replies needs no schema change.
- Ask Jev whether the player accepted or swore. Known structured input is an Elixir function.

## Link to issue/PR

- Issue #1310
