# The GM narrator gets only what the player character knows and observes

- **Date:** 2026-12-17, Fredrik, issue 1029
- **Status:** accepted (Fredrik, 2026-12-17, in issue 1029)
- **Builds on:** [0065, A name is a fact](0065-names-are-facts.md), [0068, The GM narrates the world, and the NPC Actor answers addressed talk](0068-gm-and-npc-actor-split.md)

## Decision

- The GM narrator (the opening scene and every turn that is not addressed talk) gets strictly what the player character knows and observes.
- The GM prompt has one view of the present people (`Characters.Roster.Seen`):
  - A person that the character knows (a `knows` fact) has the name and the appearance.
  - A stranger has the appearance and a neutral handle (`person_<n>`).
- No GM prompt has `own_name`, or the psyche, mood, stock, hooks, secrets or memories of an NPC. These go only to the NPC Actor call of that NPC.
- The GM never names a person that the character does not know.
- The scene and GM task prompts say: "Mention at most one or two visible details from the facts. Never invent objects that are not in the facts, and never list props."
- The Present panel shows a stranger with a `?` seal and no occupation.
- This replaces the `own_name` part of decision 0065 (option A). NPC self-introductions come from the NPC Actor (0068).
- Hobby mode: no flag and no second path.

## Why

- Fredrik (2026-12-17): the GM says only what the player character knows.
- When the GM holds an NPC sheet, a name, a mood or a secret can come out in the prose.
- "The one object that matters" made the GM invent objects that were not in the facts.

## Link to issue/PR

- Issue [#1029](https://github.com/whyse-ab/ex-tales-forge/issues/1029).
