# Items live in an object tree

- **Date:** 2026-12-16, Bobby, issue 990
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 990)
- **Builds on:** [0011, Core objects: Held by](0011-core-objects.md), [0025, Facts first, prose after](0025-facts-first-prose-after.md)

## Decision

- Every item and person in a tale is in exactly one place in an object tree: a room (on its ground), a container, a person (carried or worn), or `"gone"`.
- The `at` fact is `%{"fact" => "at", "thing" => id, "place" => holder, "quantity" => n}`. `holder` is a place id, a container id, a person id or `"gone"`. A person is `at` a place id.
- The old form `"place" => "ground"` with `"in"` is removed. There is no parallel path and no migration. Old tales may be dropped.
- A container is a thing of its own (`thing` fact, kind `container`). It is an item or a fixture. Its state is two facts: `open` or `closed`, and `locked` or `unlocked`. A container with no such fact is open and unlocked. `TalesForge.Game.Chronicle.Containers` holds the container reads.
- `Facts.perceived/2` and `Facts.perceives/2` return what the actor sees from the tree: the things and people in the room, the containers in the room, the contents of open containers, recursively, and open containers carried by people here. Nothing inside a closed container. The GM gets only this.
- `/look` lists the room by name, the people here, the things on the ground, each container here with open or closed, and the contents of open containers. It books nothing.
- `/pick up <item>` takes an item from the ground or from an open container here. From a closed container it is refused with a plain reason and moves nothing. `/drop` puts items on the ground of the room.
- A seller's stock is in the seller's stock container. The seller's definition names it in `"stock_in"`. Brenna's is the bar counter of the Valley Inn. A seller with no `stock_in` gets one open container at its place (`stock_in` fact). `Facts.stock/2` is the one stock read: `/buy`, `/sell`, `/accept`, `/offer`, `Facts.wares/2`, the stock checks, the `/buy` targets, sheets and the GM prompt use it. A seller's inventory is what the seller carries. A buyer with no stock container takes a sold item itself. Prices do not change.
- The Valley Inn has the bar counter as an open container with Brenna's stock, and a closed chest with a torch.

## Why

- Decision 0011 says every thing stores one parent, the thing that holds it. The chronicle stored the ground as a separate form, and a trader's stock as items carried by the trader.
- A trader's stock in a real container lets `/look` and the GM show where the goods are, and lets later issues lock containers (#980).
- Fredrik, 2026-12-16: items live in an object tree (place, container, person); open and locked are container facts; no exact positions inside a room yet.
- Issue [#990](https://github.com/whyse-ab/ex-tales-forge/issues/990).
