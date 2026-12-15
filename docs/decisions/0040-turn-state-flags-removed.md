# The turn keeps one path for room payments and the prose check

- **Date:** 2026-12-15, Bobby, issue 931
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 931)

## Decision

- The flags `TURN_STATE_FROM_MECHANICS` and `TURN_APPLY_OUTCOMES` are removed. Both were off in prod, so the off path is the only path now.
- The board books the action of the intent step. The GM gets the handler from before the board, with the board's decision on a buy or a sale.
- A room payment plays as a spend. The goods step gives the result, for example a missing amount. The turn adds no sleep to it.
- The prose post-check counts the `:wound` kind on every turn. It also counts `:paid` and `:item` on an unclear turn, and `:item` on a turn with no trade and no gift. It only logs.
- The code that only the on path used is deleted: `TalesForge.Game.Apply`, the room-payment rule of `TurnRules`, the sleep after a room payment, and the clock helpers for "wait until" and "sleep until morning".
- Old saves can be reset.

## Why

- Fredrik, 2026-12-14: no feature flags, and no parallel old and new paths. Tests are the safety net.
- One path is easier to read, to test and to change.
- [0025, Facts first, prose after](0025-facts-first-prose-after.md)
- [0033, A turn is a conn, and a refused or failed turn halts](0033-turn-is-a-conn.md)
