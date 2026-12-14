# Slash autocomplete has its own config flag, and the player is the character

- **Date:** 2026-12-14, Bobby, spike issue 916
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 916)
- **Builds on:** [0025, Facts first, prose after](0025-facts-first-prose-after.md)

## Decision

- Issue 916 asks for "the same flag as #914". Spike 914 has no flag: it is off because only tests call it. So this spike adds one flag, `config :ex_tales_forge, :slash_commands`. It is off by default, so it is off on prod and in dev. It is on in tests.
- When the flag is on, the play form sends each change to the server. Input that starts with `/` shows chips from the engine's allowed commands (`TalesForge.Game.slash_commands/2`). A submitted slash command goes to the fact ledger (`TalesForge.Game.slash_command/3`), and the engine's reply shows in the story. Other text plays a normal turn.
- In the ledger, the player is the session's player character id.
- When the flag is off, the play form is the same as before.

## Why

The issue keeps the feature off on prod. One config flag is the smallest switch, and it follows `:focus_group_enabled`. A live session has no seeded ledger yet, so until a later step seeds it, the chips show only `/look`.
