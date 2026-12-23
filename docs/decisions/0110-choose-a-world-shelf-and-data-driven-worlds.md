# Choose a World shelf and data-driven worlds layer

- **Date:** 2026-12-23, Bobby, issue 1209
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 1209)

## Decision

- Signed-in `/` (`TalesForgeWeb.HomeLive`) renders the Choose a World shelf instead of the old single-adventure card, "Your tales" sidebar and quick-start button.
- World metadata and copy live in `priv/worlds/*.json` and load at runtime through `TalesForge.World.Worlds` (exposed via `TalesForge.World`). `lib/` holds no hardcoded world prose, so adding a new world is pure data.
- Each adventure pack declares its `world` and `card_image` in `adventure.md` frontmatter, exposed via `TalesForge.World.Adventures.for_world/1`.
- Each playable world has a frontispiece at `/worlds/:world` (`TalesForgeWeb.WorldLive`) that presents the world and its offered adventures linking into `/new/:adventure`.
- Returning players with a resumable session (`:active` or `:paused`) or unfinished character draft see a bookmark ribbon at the top of `/` linking straight back to their latest tale.
- The obsolete quick-start path (`HomeLive` `new_session` event and `TalesForge.Game.Tales.quick_start/2`) is removed in the same change.

## Why

- Players who sign in should pick a world with clear framing before entering an adventure and character creation, with zero auto-start surprises.
- Keeping world prose in `priv/worlds/*.json` follows ETC (Easy To Change): shipping a new setting needs no code edits to the shelf or frontispiece templates.
- Replacing the old home and quick-start flow directly keeps one clear path with no dead delegates or feature flags.

## Alternatives rejected

- Hardcoding Merovingia and London 1888 copy in LiveView templates: makes every new world a code change.
- Keeping the quick-start Elara Voss button behind a flag: Tales Forge is in hobby mode and ships one clean path without parallel old layouts.

## Link to issue/PR

- Issue #1209
