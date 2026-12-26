# Leaving in words goes out through the way out

- **Date:** 2026-12-26, Bobby, issue 1274
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1274)

## Decision

- Before the Jev slot call, the chronicle free-text read checks in Elixir whether the player's own action leaves the current place. The player's own action is the text outside quotation marks when that text has words of its own. When the whole line is quoted, or has no quotes, it is the whole line.
- A leave is an existing way-out phrase (`Intent.WayOut`), a clause that is "I'm leaving", "I leave" or "Im leaving", or a move toward the door. Words that only speak about leaving later are not a leave.
- A leave becomes `/go out`, resolved by `Commands.Go` and `Movement.way_out/2`. When the text names another place, that place wins, and the read stays as it was.
- When the current place has no way out and two or more routes, the leave is a chronicle clarify that names the routes. It books nothing and uses no tick.
- `/go` stays the only way to change place (#947). The turn pipeline does not move anyone.

## Why

- In Meredith Ashtone's playtest, "I'm leaving!" and "I leave the tavern" were booked as speech. The player character stayed in the Valley Inn.
- Known structured input is an Elixir function, so Jev is not asked whether a leave is a leave.

## Link to issue/PR

- Issue #1274
