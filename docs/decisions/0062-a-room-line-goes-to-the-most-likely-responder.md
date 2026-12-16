# A line to the room goes to the most likely responder

- **Date:** 2026-12-16, Bobby, issue 1015
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1015)
- **Replaces:** the group reaction of [0061](0061-a-say-with-no-target-is-said-to-the-room.md). The rest of 0061 stays.
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md), [0061, A /say with no target is said to the room](0061-a-say-with-no-target-is-said-to-the-room.md)

## Decision

- An engine refusal is never in the story. The engine books the refusal and gives its plain reason, for example "you see no Cobb here". The play page shows no engine line for it. The narration tells it in the world.
- Words to the room go to the most likely responder:
  1. The person here who spoke to the player most recently answers first. That is the other person of the last `said` fact between the player and a person here.
  2. Else the keeper of the room answers, as in 0061 (at the inn, the innkeeper).
  3. Else nobody answers, and the words fall flat. The `said` fact has `"listener" => nil`.
- The narrator does not ask the player an in-world question about who answers.

## Why

- Fredrik, on issue 1015 (2026-12-16): "If a clear person is in charge of the room (for example the bartender in a bar), that person responds. Otherwise, either a "funny guy" NPC answers, or nobody answers and the line falls flat."
- No "funny guy" trait exists in the character data, so the line falls flat.
- "The engine refuses: …" in the story is engine wording and breaks the story.

## Alternatives rejected

- The room answers with a group reaction (0061): Fredrik replaced it.
- The narrator asks in-world who the player turns to (issue 1015, item 3 as written): Fredrik dropped it.
- A new "funny guy" trait: a new concept, not needed now.
