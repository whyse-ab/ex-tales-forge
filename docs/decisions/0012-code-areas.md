# Code areas: lib follows the core objects

- **Date:** 2026-12-12, agreed by Fredrik
- **Status:** accepted
- **Turn done:** 2026-12-13, in five parts: #881, #882, #883, #884, #885. `TalesForge.Turn` is the public module.
- **Builds on:** [0011, Core objects](0011-core-objects.md)

## Context

`lib/ex_tales_forge` has 31 folders and 41 loose files at the top level, with no grouping. Jev alone is mentioned in 105 files and lives in at least three places (`game/jev_intent.ex`, `intent_jev/`, `intent_eval/`). Code does not follow the objects agreed in 0011, so a change to one concept touches many folders.

## Decision

### Areas

`lib/ex_tales_forge` is grouped into a few areas. Each area has one public module, and other areas call only that module.

| Area | Public module | Holds today's |
|---|---|---|
| Characters | `TalesForge.Characters` | `game_character`, `character_creation`, `character_drafts`; Memory is a submodule, `TalesForge.Characters.Memory` |
| World | `TalesForge.World` | `world`, `locations`, `canon`, `fronts`, `scenes`; Overlays later |
| Items | `TalesForge.Items` | the item catalogue, instances and stacks, inventory |
| Turn | `TalesForge.Turn` | the turn engine in `game`: intent, mechanics, combat, trade, `turn_records`, `game_sessions` |
| AI | `TalesForge.AI` | `llm`, `prompt`, `gm_reasoning`, `ai_calls`, `costs`; Jev as `TalesForge.AI.Jev` |
| Accounts | `TalesForge.Accounts` | `player_auth`, `admin_auth`, `reviewer_auth`, `players`, `bearer_token` |
| Ops | `TalesForge.Ops` | tooling that is not the game: `playtest`, `intent_eval`, `deploy_lanes`, `code_heat`, `dep_warnings`, `admin` |

2026-12-14: the Turn area is now Game (`TalesForge.Game`, `lib/ex_tales_forge/game/`), see 0024.

### Rules

- An area's schemas live in that area, not in a shared `schemas` folder.
- Supplier-specific code stays in adapter modules named after the supplier, behind the area's interface.
- `TalesForge.Turn` decides; `TalesForge.AI` only speaks ([0009](0009-engine-decides-ais-speak.md)).

### How we get there

- No big-bang move. Code moves into its area when an issue touches it.
- The first refactor issue puts every Jev call behind `TalesForge.AI.Jev`.
- Once most code has moved, a CI check stops calls into another area's internal modules.

## Consequences

- A change to one concept, such as Items, lands in one folder.
- Bobby has a map: new code goes into its area from now on.

- **Alternatives rejected:** One large reorganisation PR (risky, gives the player nothing). Memory as its own area (Memory belongs to a Character, per 0011).
