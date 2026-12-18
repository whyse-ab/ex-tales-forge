# The prefix form /say to <person>: <words> names its listener, and the NPC Actor writes the NPC in the third person

- **Date:** 2026-12-18, Bobby, issue 1041
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1041)
- **Builds on:** [0046, /say is a core verb](0046-say-is-a-core-verb.md), [0061, A /say with no target is said to the room](0061-a-say-with-no-target-is-said-to-the-room.md), [0062, A line to the room goes to the most likely responder](0062-a-room-line-goes-to-the-most-likely-responder.md), [0068, The GM narrates the world, and the NPC Actor answers addressed talk](0068-gm-and-npc-actor-split.md)

## Decision

- A slash `/say` accepts the prefix form `to <person>: <words>` and `to <person>, <words>`, next to the suffix form `<words> to <person>`.
- The person is a person of the chronicle, by id, name or first name. The match ignores case and extra spaces.
- When the prefix names no person, or has no colon or comma, the words go to the room, as before.
- The NPC Actor writes the NPC's own speech and deeds in the third person. "You" is the player character only.

## Why

- The game shows the prefix form itself: the command line of `/say` is `/say to <person>`.
- Before, the prefix form named no listener. The words went to the room, and the person who spoke last answered.
- The NPC Actor prompt had the GM rule "second person". The NPC sheet is under `## You`, so the model wrote the NPC's deeds as "you".

## Alternatives rejected

- Accept `to <person> <words>` with no colon or comma: `/say to the market we go` would be hard to tell from a listener.
