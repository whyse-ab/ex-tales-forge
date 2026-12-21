# 0095, Keep player prose in YOU SAID and hide unknown names

- **Date:** 2026-12-21, issue 1141
- **Status:** accepted (2026-12-21)
- **Decision:**
  - `TalesForge.Game.Chronicle.Command.turn_line/3` returns the player's own trimmed text for free-text `/say` turns instead of rewriting it to `/say <text> to <name>`.
  - `TalesForge.Game.Sessions` marks `said: true` in turn options and `TalesForge.Workers.ProcessTurn` forwards it so `TalesForge.Game.Chronicle.Say.read/1` reads the turn's `said` fact without requiring a `/say` prefix on `raw_action`.
  - Chronicle `said` facts continue to store canonical character IDs for listener tracking and NPC responses, separate from UI display.
  - Explicit slash commands (`/say ...` and `'...`) keep their typed command line unchanged.
  - Any other system-generated command line from `Command.turn_line/3` checks `TalesForge.Game.Chronicle.Names.knows?/3` and uses `Names.shown/3` for unknown strangers so canonical names never leak into *YOU SAID*.
- **Why:** Rewriting free-text speech into `/say ... to <canonical name>` broke manuscript immersion in *YOU SAID* and leaked the canonical names of unknown strangers. Separating Chronicle facts from display prose keeps NPC routing exact while showing what the player wrote.
- **Alternatives rejected:**
  - Keeping a parallel display field or feature flag alongside the old `/say ... to <name>` rewrite.
  - Stripping `/say` only in the LiveView template, which would still store rewritten text in `turns.player_action`.
- **Link to issue/PR:** #1141
