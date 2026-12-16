# Skills are passive or come from smart objects

- **Date:** 2026-12-16, Bobby, issue 980
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 980)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md), [0035, Slash commands declare their grammar](0035-commands-declare-their-grammar.md), [0045, Core verb list](0045-core-verb-list.md), [0050, Jev slot questions](0050-jev-slot-questions.md), [0054, Items live in an object tree](0054-items-live-in-an-object-tree.md), [0055, Skills and checks go back to d20](0055-skills-back-to-d20.md)

## Decision

- Skills are of two kinds.
- **Passive skills** (social, trade, perception, endurance and the like) have no verb. They change how the core verbs (`/say`, `/ask`, `/buy`, `/examine`, `/go` and others) turn out. The modifiers come in a later issue.
- **Action skills** come from smart objects, the pattern of The Sims. A thing in the world offers an action: a lock offers "pick", a trap kit offers "set". The thing offers the verb only when the thing is here and the character has the skill (and the tool, if one is needed). The skill level decides how the action turns out. Players and NPCs use the same rule, read from the facts of the character. No verb exists without its thing.
- The core verb list stays short. Jev's verb question and the slash chips add the verbs that the things here offer to this character.
- `/skills` shows the skills of the character, both kinds, with their levels. It is always offered and books nothing.
- One table, `TalesForge.Game.Chronicle.Objects`, gives each smart object its verb, skill, tool and difficulty. Its place and its state (open or closed, locked or unlocked) come from the object tree and the container facts (decision 0054).
- The first smart object is a locked crate in the old adit. It offers `/pick` to a character with lockpicking above 0 who carries lockpicks. `/pick` takes no argument, so it does not clash with `/pick up <item>`.
- The engine decides the outcome in Elixir with one d20 check (decision 0055), with no learning points. A success books `unlocked` and `open`. The `check` fact books the roll, so a replay gives the same result. The GM only narrates the reply.
- The chronicle books the skills and stats of each character in one `skills` fact at the start and when a character joins.
- A place can author a locked container: `locked <name>` in its `containers` list books `closed` and `locked` (decision 0056).

## Why

- A long verb list for each skill is hard to learn and hard to change. A verb that only a thing here offers keeps the menu short and makes every verb do something in this scene.
- Known structured input gives structured output: whether an action is offered and how it turns out are Elixir functions, not an LLM call.
- Issue [#980](https://github.com/whyse-ab/ex-tales-forge/issues/980). Fredrik decided the split on 2026-12-16.
