# Out-of-sight things are hidden until revealed

- **Date:** 2026-12-16, Bobby, issue 1009
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1009)
- **Builds on:** [0025, Facts first](0025-facts-first-prose-after.md), [0054, Items live in an object tree](0054-items-live-in-an-object-tree.md), [0056, Places author their containers in the world data](0056-places-author-their-containers.md)

## Decision

- The GM gets only what the engine calculates that the character sees from where the character stands.
- A place can author a container as out of sight: `hidden locked lockbox: quills_letter` in its `containers` list. A new tale books one `hidden` fact for it.
- A person sees a hidden container, and what is in it, only after a `revealed` fact for that person: `%{"fact" => "revealed", "thing" => id, "who" => person}`.
- `Containers.visible/2` is the one read. The GM narration, `/look`, `/pick up` and the chips use it.
- `/look` lists only what is in plain sight. It never reveals a hidden thing.
- An NPC that shows or tells of a hidden thing books `revealed` (the chronicle request `{:reveal, npc, thing, who}`). A later search verb will book it too.
- At the Valley Inn the lockbox and the chest are hidden, behind the bar.

## Why

- Fredrik played the Tin Valley start, and the GM told of the lockbox and the chest behind the bar. The player must learn of them in play.
- Issue [#1009](https://github.com/whyse-ab/ex-tales-forge/issues/1009).
