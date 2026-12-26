# Property tests check Chronicle conservation and offers at the command boundary

- **Date:** 2026-12-26, Bobby, issue 1286
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1286)

## Decision

- Test conservation and offer soundness at the pure in-memory `Chronicle.Commands` boundary first. The test runs `Commands.parse/2`, `Commands.run/2` and `Commands.booked/3` on chronicle rows, with no database and no model. This keeps one source of truth with the engine, runs in under a second, and shrinks a failure to a minimal command sequence.
- Keep the test world synthetic and adventure-agnostic. The world names its own places, characters and items, and reads no Tin Valley ids.
- An open offer ends when the seller or the listener moves. `Chronicle.Offers.open/2` returns nil when a `move` of the seller or of the listener comes after the offer, and when the seller is not at the listener's place.

## Why

- A separate TLA+ spec can drift from the engine. The command boundary tests the engine itself.
- Hardcoded Tin Valley ids couple generic mechanic tests to one adventure (decision 0125).
- The property test found two offer bugs: a seller apart from the player opened an offer with no listener, which the player then saw, and a move of the player or the seller left the offer open. Decision 0132 models an offer as a proposed exchange that cancels on a move.

## Alternatives rejected

- Write a separate TLA+ spec of the Chronicle commands.
- Book a closing `offer` fact in each move path. A character leave books its move outside the commands, so a read of the moves covers every path.

## Link to issue/PR

- Issue #1286
