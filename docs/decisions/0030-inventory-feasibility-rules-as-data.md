# Inventory feasibility rules are data, checked in CI before play

- **Date:** 2026-12-14, Bobby, issue 834
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 834)
- **Builds on:** [0020, Goods move only through the engine](0020-goods-move-only-through-the-engine.md), [0029, Starting goods come from the character definition](0029-starting-goods-from-definition.md)

## Decision

- The goods that each occupation needs are data in `priv/rules/inventory_feasibility.json`. A requirement is "at least one of" a list of item ids (`any_of`) or at least one item of a named group (`group`). The group `catalogue` is every item of `priv/characters/items.json`. An occupation with no rule is not checked.
- `TalesForge.Items.Feasibility` checks every seed NPC file (`priv/npcs/` and the `npcs/` folders of the adventure packs) against the rules. It is pure: it does not read the database and does not change the stock.
- The test `test/ex_tales_forge/items/feasibility_test.exs` runs the check in CI (`mix test`). A failure lists each character with its file and the missing requirement. The test also makes sure that every item id in the rules is in the catalogue.
- First rules: innkeep and barkeep need food and drink, smith needs tools or smith goods, herbalist needs remedies, merchant needs at least one item for sale.

## Why

Fredrik, 2026-12-09: the system only offers what actually exists, and a check before play makes sure every character's inventory fits the role. Rules as data make a new role a data change, not a code change (ETC).
