# Appearance on entities, and /look as a casual glance

- **Date:** 2026-12-17, Bobby, issue 1022
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1022)
- **Builds on:** [0025, Facts first](0025-facts-first-prose-after.md), [0054, Items live in an object tree](0054-items-live-in-an-object-tree.md), [0056, Places author their containers in the world data](0056-places-author-their-containers.md), [0060, Out-of-sight things are hidden until revealed](0060-out-of-sight-things-are-hidden-until-revealed.md)

## Decision

- An entity keeps its internal truth (name, mood, stock counts, container contents) apart from its observable `appearance`.
  - A person: the `## Appearance` section of its pack file.
  - An NPC's `## Appearance` stands alone as a person. It uses age, sex, physical attributes and clothing only: no names, no occupations and no loose fragments of detail.
  - A place: the `appearance:` line of its frontmatter, else its blurb.
  - A fixture or a container: its line in the `appearances:` list of its place, else its name.
  - An item: its `"appearance"` in `priv/characters/items.json`, else its name.
  - A new tale books the appearance on the `thing` facts of people and items, and on the `place` facts. A `place` fact also carries the `appearances:` lines of its fixtures and containers.
- `/look` is casual. It gives the room, the people, the fixtures and containers, and the loose things on the ground, by appearance. It gives no moods, no counts, no contents of containers and no hidden things. The narrator surveys the scene from this glance only.
- `/search` is thorough. A later issue adds it.
- Names stay behind the appearance until a `knows` fact is booked. The next issue adds this.

## Why

- Fredrik, after a look around the Valley Inn listed the stock on the bar counter: "You don't see anyone's name or mood. You see their appearance and mannerisms."
- Fredrik: "Look is casual, investigate is thorough."
- Issue [#1022](https://github.com/whyse-ab/ex-tales-forge/issues/1022).
