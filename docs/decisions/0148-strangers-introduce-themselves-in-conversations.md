# Strangers introduce themselves in admin conversations

- **Date:** 2026-12-28, Bobby, issue 1332
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1332)
- **Builds on:** [0065, A name is a fact](0065-names-are-facts.md), [0069, The GM gets only what the character knows](0069-gm-gets-only-what-the-character-knows.md), [0096, Explicit stranger cue](0096-explicit-stranger-cue-frontmatter.md), [0138, Epistemic primitives](0138-epistemic-primitives.md), [0144, Off-game conversations in admin](0144-off-game-conversations-in-admin.md)

## Decision

- Fredrik approved on 2026-12-28: in off-game admin conversations, two characters who are strangers learn each other's names only when one of them introduces themselves.
- Each character prompt uses only what that character knows (decision 0138).
- A stranger shows the stranger label of the game: the `cue`, else the appearance, else "a stranger". The label has no name and no role. The same label marks the stranger's earlier lines and the "Say your next line to ..." sentence.
- At the start, the player character and a character in `known_at_start` know each other's names. Every other pair starts as strangers.
- A character learns the other name when the other character says their full name or first name in quoted speech. The match is the rule of `TalesForge.Game.Chronicle.Commands.Introduced` (#1204). The prompt builder reads the stored lines, so no new column is needed.
- Until the listener knows the name, the narration outside quotes shows the stranger label in place of the other character's full name, first name and last name. The stored lines and the admin pages keep the real names.
- The judge prompt keeps the names, because the judge is not a character.
- Hobby mode: the new prompt replaces the old one, with no flag and no second path.

## Why

- In a saved production conversation, the player character called the innkeeper by name before the innkeeper said "Call me Brenna, lass." The prompt gave the name away.

## Link to issue/PR

- Issue #1332
