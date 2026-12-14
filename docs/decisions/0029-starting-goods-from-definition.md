# Starting goods come from the character definition; the word helpers are Items.Words

- **Date:** 2026-12-14, Bobby, issue 921
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 921)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md), [0028, Live goods play on the fact ledger only](0028-live-goods-on-the-ledger.md)

## Decision

- The `inventory` and `coins` columns of `characters` are dropped. The starting facts of the ledger read each character's starting goods and coins from its `definition`: a player's `inventory` and `coins`, a pack NPC's `stock` and `coins`. The definition is written once, when the row is written.
- `items/goods.ex` is deleted. Its own functions (`item_quantity`, `add_item`, `remove_item`, `find_item_index`) had no caller after the trade code went.
- The helpers in `items/goods/words.ex` are still needed by the intent read, the premise check, the state facts and the outcome record. They move unchanged to `lib/ex_tales_forge/items/words.ex` as `TalesForge.Items.Words`, the one place for them. The rename map gets the pair `Items.Goods.Words` → `Items.Words`.

## Why

Issue 921 drops the columns, so the ledger needs another source for the starting kit. The definition already holds it, so no new store is needed. Issue 921 asks to move a helper that is still needed to its user. The helpers have five users, so they stay in one module of their own, and that module gets a name that does not carry the deleted `Items.Goods`.
