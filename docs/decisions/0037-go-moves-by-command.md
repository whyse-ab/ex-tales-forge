# /go moves a character by a typed command

- **Date:** 2026-12-15, Bobby, issue 947
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 947)

## Decision

- Moving to a place is the typed command `/go <place>` (alias `/walk`). The ledger checks the route, then books a `move` fact and an `at` fact. The GM only narrates the way and the arrival.
- `/go` is the only way a character changes place. A move intent that reaches the turn plays as words and moves no one. Players and NPCs use the same checks.
- The places of the world are `place` facts on the ledger, with one `features` fact. `Movement` and `Travel` read them back as a world map.
- The `move` fact holds the travel ticks. The ledger tick and the world clock advance by those ticks. The ledger tick advances by at least 1.
- A refusal books one `ledger.refusal`, moves nothing and uses no tick. `/go` alone asks for the place and books nothing.
- Right after the ledger books a `move` fact, one function copies the ledger place of the person who moved to its character row and, for the player, to the session world. It also advances the world clock and marks the new place as described.
- The old move path is deleted: the move step of the turn in `Resolution`, the note for a move to no known place, the turn checks that kept a move in the same place or held a move back, the rule that walked before a trade, and the place of a refused walk.
- The walk to a spot inside the room stays as it is.

## Why

- One way to move gives one set of checks for the route, the refusals and the time. The turn no longer decides where a character goes.
- The ledger holds the place of each character, so the stored places follow the ledger.
