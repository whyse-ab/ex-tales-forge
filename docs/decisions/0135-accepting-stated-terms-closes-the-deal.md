# Accepting stated terms closes the deal, with no skill roll

- **Date:** 2026-12-26, Bobby, issue 1276
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1276)

## Decision

- Accepting the terms a character just stated is plain talk. Elixir reads the player's words and the listener's last reply. The turn rolls no skill, and books one `agreed` fact between the player and the listener. No coins or items move.
- The agreement is a chronicle fact, so later turns read it instead of relying on the prose.
- The LLM writes the confirmation prose only. Elixir decides that the deal is closed, and the character voice prompt says so.
- While a trade offer is open, "deal" keeps today's meaning: it buys the offer.

## Why

- A social skill is only for changing the mind of someone who resists, against their interest. Accepting stated terms changes nobody's mind.
- Without a recorded agreement, each acceptance was answered as one more step of the negotiation, and a failed Persuasion roll hardened the character.

## Alternatives rejected

- Ask Jev whether the player accepted. Known structured input is an Elixir function.
- Let the character voice decide from the recent talk alone. The prose does not record the agreement, so the next turn can reopen the terms.

## Link to issue/PR

- Issue #1276
