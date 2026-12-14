# Slash autocomplete is always on, and the player is the character

- **Date:** 2026-12-14, Bobby, spike issue 916
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 916)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md)

## Decision

- The play form sends each change to the server. Input that starts with `/` shows chips from the engine's allowed commands (`TalesForge.Game.slash_commands/2`). A submitted slash command goes to the fact ledger (`TalesForge.Game.slash_command/3`), and the engine's reply shows in the story. Other text plays a normal turn.
- In the ledger, the player is the session's player character id.
- There is no feature flag. Slash autocomplete is on everywhere (Fredrik, 2026-12-14).

## Why

Issue 916 asks for "the same flag as #914". Spike 914 has no flag. Fredrik's rule from 2026-12-03 says that nothing on prod hides behind a flag and new work ships visible. A live session has no seeded ledger yet, so until a later step seeds it, the chips show only `/look`.
