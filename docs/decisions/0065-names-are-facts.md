# A name is a fact: the character knows a name only after a knows fact

- **Date:** 2026-12-17, Bobby, issue 1023
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1023)
- **Builds on:** [0025, Facts first](0025-facts-first-prose-after.md), [0060, Out-of-sight things are hidden until revealed](0060-out-of-sight-things-are-hidden-until-revealed.md), [0064, Appearance on entities, and /look as a casual glance](0064-appearance-and-look.md)

## Decision

- The chronicle holds `%{"fact" => "knows", "who" => observer, "person" => subject}`. `Names.knows?/3` is the one read. A person always knows their own name.
- The engine books `knows` from three sources:
  - The start: `known_at_start: [<slug>, ...]` in `adventure.md`. Swords of Tin Valley has none, so the character knows no one at the start.
  - An introduction, or someone who names a person: after the GM writes the turn, Jev reads the reply for the name that the character hears (`Chronicle.Introductions`). The options are the names of the people that the character does not know. Code matches no name in the prose.
- Until `knows`, the player gets the appearance: the Present panel, the heading of an NPC line, `/look` and the narrator input ("The character sees people").
- The GM gets a stranger by appearance and a neutral handle (`person_<n>`): "Scene now", the first-meeting rule and the allowed moves of all NPCs. The stranger's own block in "Present NPCs" has the handle as `id`, no `name`, and the real name only in `own_name`, which the GM says only when that person gives their own name (option A).
- Old chronicles may be dropped. There is no flag and no second path.

## Why

- Fredrik: "does my character really know all these characters by name already?" and "You don't see anyone's name or mood. You see their appearance and mannerisms."
- Fredrik (2026-12-16): the character does not know people by name before they are introduced or named.
- Fredrik (2026-12-17): option A. The GM knows the real name of a stranger, so the stranger can introduce themselves, and Jev books `knows` on the real name. No one is known at the start of Swords of Tin Valley.

## Alternatives rejected

- Option B, no name anywhere in the GM context: then a stranger cannot give their real name, and only `known_at_start` or another person can book `knows`.
- Code that matches names in the GM prose: decision 0025 keeps prose reads with Jev.

## Link to issue/PR

- Issue [#1023](https://github.com/whyse-ab/ex-tales-forge/issues/1023).
