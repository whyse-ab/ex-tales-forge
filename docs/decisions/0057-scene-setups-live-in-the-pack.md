# Scene setups live in the pack

- **Date:** 2026-12-16, Bobby, issue 1001
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1001)
- **Builds on:** [0056, Places author their containers in the world data](0056-places-author-their-containers.md), [0054, Items live in an object tree](0054-items-live-in-an-object-tree.md)

## Decision

- Each `[[Name]]` in a scene file (`docs/adventures/**/scenes/*.md`) names an entity of the Tin Valley pack, base and extensions: a place, a container that a place authors, an NPC or a catalogue item, by its name, its id or one of its aliases. Case is ignored. A link in backticks is an example, and the check skips it.
- The check is a test (`test/ex_tales_forge/world/scene_links_test.exs`), so `mix test`, CI and `mix ci` run it with no new task. It reads the pack through `TalesForge.World.Pack` and the containers through `Start.Rooms`. It fails with the file, the line and the link.
- An NPC can have `"aliases"` in its JSON file. Unnamed extras use them: the two guild men are `guild_man` and `guild_man_2`, with the alias "guild men".
- A seller's `"stock"` goes in its stock container. A seller's `"inventory"` is what it carries, apart from its stock and not for sale. A character with no stock carries its `"inventory"`, as before. Brenna carries the lockbox key.
- An NPC's `"owns"` lists the containers it owns. The new tale books one `owns` fact for each. `/pick up` takes nothing from a container that a person owns, as from a seller's stock container. The lockbox behind the bar is Brenna's, and so is Quill's letter in it. No place id is in Elixir code.

## Why

- Scene files are the author's plan for a scene. A link to nothing is a silent error that Gentry finds only on playtest. A test finds it at once.
- Before, an `"inventory"` on a seller was ignored, so a seller could not carry a thing that is not stock.
- Ownership is authored state, so it is data in `priv/` (decision 0056), not code.
- Fredrik, 2026-12-16, on issue 1001: plain traits for Lem Drury and the guild men, the guild men stay unnamed extras, Osric stays in the Market Square.
- Issue [#1001](https://github.com/whyse-ab/ex-tales-forge/issues/1001).
