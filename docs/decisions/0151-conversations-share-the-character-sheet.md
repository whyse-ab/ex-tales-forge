# Conversations share the character sheet

- **Date:** 2026-12-28, Bobby, issue 1339
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1339)
- **Builds on:** [0068, GM and NPC actor split](0068-gm-and-npc-actor-split.md), [0081, Prices in fewest coins](0081-prices-in-fewest-coins-and-one-settle-path.md), [0144, Off-game conversations in admin](0144-off-game-conversations-in-admin.md), [0148, Strangers introduce themselves in admin conversations](0148-strangers-introduce-themselves-in-conversations.md)

## Decision

- Fredrik chose on 2026-12-28: off-game admin conversations use the static parts of the in-game character sheet, so each character knows its own inventory, offers and prices, hooks and secrets, and knows whether the other character is a stranger.
- `TalesForge.Characters.Sheet.static/2` builds the game-free static sheet from a character definition, its carried items and its offers. `TalesForge.Characters.static_sheet/2` exposes it to other areas.
- `Characters.Sheet.format/3` (in the game) and `Ops.Conversations.Prompt.build/2` (off the game) both use it. The separate field list `@setup_keys` is gone. `TalesForge.Characters.Roster.Block` is gone, because the sheet was its only caller.
- The in-game caller still gives the current Chronicle inventory, the trust-adjusted prices and the Chronicle hook view, and still adds the memories and the meeting field. The in-game sheet output stays the same.
- A conversation reads the starting inventory and offers from the character data in its setup. The shared code normalizes them as a game start does: a missing quantity is 1, empty quantities are left out, and a missing name falls back to the item id. Prices are the authored base prices, shown by `World.money/1`, because a conversation has no trust score.
- The conversation prompt adds demeanor, motivations, skills and stats when the character has them. It leaves out the personality traits of the motivations, because the OCEAN traits already show them.
- `Ops.Conversations.Strangers` adds one line to each conversation prompt:
  - Strangers: the other character is a stranger, and the speaker follows its own rules about what it tells strangers.
  - After an introduction: the speaker now knows the other character's name, but they only just met, and learning a name does not make them trusted.
  - Known at the start: the speaker knows the other character. The line does not speak of trust.
- The line never names the other character. The hiding of stranger names from decision 0148 stays.
- A short line tells the character to stay consistent with its own facts and to use its listed prices, even when its direction encourages gossip or tangents.
- Single conversations and both conversations of a round use the same prompt builder. A conversation creates no game and reads no game.
- Hobby mode: the new prompt replaces the old one, with no flag and no second path.

## Why

- In saved production conversations, a character quoted the wrong price for an item, spoke of a dead character as alive, and told a stranger about a secret letter. The conversation prompt uses the in-game system prompt, which promises these facts, but it copied only a short list of fields.

## Alternatives rejected

- Add the missing fields only to the conversation prompt. This duplicates the sheet, and the two drift apart again.

## Link to issue/PR

- Issue #1339
