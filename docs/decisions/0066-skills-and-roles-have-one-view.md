# /skills shows the Character tab rows, and the narrator gets each NPC role

- **Date:** 2026-12-17, Bobby, issue 1028
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1028)
- **Builds on:** [0064, Appearance on entities, and /look as a casual glance](0064-appearance-and-look.md), [0065, A name is a fact](0065-names-are-facts.md)

## Decision

- `Chronicle.SkillRows.of/1` is the one view of the skills. `/skills` and the Character tab both show it: the clean label ("Melee combat") and the level that rolls use (trained level plus the stat bonus).
- The start books the `role` of an NPC definition (for example `innkeep`) on the `thing` fact of the person.
- The narrator gets each person with the role: "Brenna Holt, the innkeep", or the appearance with the role for a stranger. A role is what the character sees (a woman behind the bar), not a name, so decision 0065 stays true.
- `/look` keeps the glance of decision 0064.

## Why

- Issue 1028: `/skills` showed the trained level with the raw key (`melee_combat 1`), and the tab showed the level that rolls use (`Melee combat 2`).
- Issue 1028: the narrator had no role, so it guessed one and called Brenna "the serving girl".

## Link to issue/PR

- Issue [#1028](https://github.com/whyse-ab/ex-tales-forge/issues/1028).
