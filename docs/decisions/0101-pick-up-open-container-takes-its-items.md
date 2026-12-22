# 0101, Picking up an open unowned container takes its items

- **Date:** 2026-12-22, issue 1172
- **Status:** accepted (2026-12-22)
- **Builds on:** [0054, Items live in an object tree](0054-items-live-in-an-object-tree.md), [0100, Plain-English Old mine tunnel, oiled-parts stash and enclosing places in PlotDepth](0100-tin-valley-inn-yard-mine-tunnel-and-enclosing-places.md)

## Decision

- `/pick up <container>` on a visible, open, unowned container (such as `waxed cloth bundle` in `old_adit`) moves every visible item inside that container directly into the actor's inventory and leaves the container empty.
- `/pick up` on a closed container refuses with `the <name> is closed`.
- `/pick up` on an owned container refuses with `that is <owner>'s; ask <owner> for it`.
- `/pick up` on an empty open container refuses with `the <name> is empty`.
- `Allowed.Menu` includes visible, open, unowned, non-empty containers in Jev's `:item` slot options so free-text phrases such as "I take the bundle" route to `PickUp`.

## Why

`Facts.inventory/2`, `Checks.carried/3`, `Cast.goods/1`, and the Character tab Inventory all read `kind == "item"` stacks whose holder is the actor. Moving the items directly to the actor makes every picked-up clue item appear in the Character tab at once and lets the player drop, give, or sell each item individually without changing the inventory model.

## Alternatives rejected

- Moving the container itself to the actor: `Facts.inventory/2` would hide both the container (`kind == "container"`) and its contents (still held by the container), and fixed room containers such as shelves would need separate portability flags.

## Link to issue/PR

https://github.com/whyse-ab/ex-tales-forge/issues/1172
