# A /say with no target is said to the room

- **Date:** 2026-12-16, Bobby, issue 1010
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1010)
- **Changed by:** [0062, A line to the room goes to the most likely responder](0062-a-room-line-goes-to-the-most-likely-responder.md): the person who spoke to the player most recently answers first, and with no keeper the words fall flat instead of a group reaction.
- **Replaces:** the rule of [0046](0046-say-is-a-core-verb.md) that the engine refuses and does not guess when more people are here and no person is named.
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md), [0046, /say is a core verb](0046-say-is-a-core-verb.md), [0059, A command is a verb, slots and a time cost](0059-a-command-is-a-verb-slots-and-a-time-cost.md)

## Decision

- A `/say` with no person named is said to the room.
- With one other person here, the words go to that person, as before.
- With more people here, the engine picks the person who answers from the character definitions. The person whose occupation is the `keeper` of the place answers (at the inn, the innkeeper greets newcomers). When more people have that occupation, the highest extraversion answers, then the highest agreeableness.
- When no person has the occupation of the place, the room answers with a short group reaction from the GM, in character. No person is named as the listener, and the `said` fact has `"listener" => nil`.
- With nobody here, the engine keeps the refusal "nobody here hears you".
- The `said` fact records who answered. The listener answers in a turn, as before. A price question in a room `/say` keeps working when the person who answers is a seller.
- The start books one `traits` fact for each person, with the occupation, extraversion and agreeableness of its definition. A place names its `keeper` in its world data. The engine reads these facts. There is no hand-kept list in code and no branch on player or NPC.
- The refusal "say who you speak to" is gone. Nothing in the story says "engine".
- The eval line of a room `/say` names the person who answers, or is `/say` when the room answers as a group.

## Why

- At the Valley Inn start, `'evening! cold night isnt?` showed "The engine refuses: say who you speak to: ..." and then GM prose said that nobody answered.
- A greeting to the room is a normal thing to do in a story. The innkeeper is the natural person to answer it.

## Alternatives rejected

- Refuse and ask the player to name a person: it shows engine wording and breaks the flow of the story.
- Pick the person with the highest extraversion first: at the inn, the occupation fits the scene better.
