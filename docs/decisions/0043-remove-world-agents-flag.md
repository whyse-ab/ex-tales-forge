# The turn has no world agents, and prices come from the ledger

- **Date:** 2026-12-15, Bobby, issue 933
- **Status:** proposed (Fredrik accepts it when he merges the PR of issue 933)

## Decision

- The flag `WORLD_AGENTS` is removed. It was off in prod and it was not a Fly secret, so the off path is the only path now.
- The world-agents prototype is deleted: the agent processes (`TalesForge.World.Entity`), the fact read after the turn (`TalesForge.World.Extract` and its `fact_extract` LLM call), the server price step and its payment, and the prompt sections for world facts and prices. It stays in git history.
- `TalesForge.World.Prices` keeps only `money/1`. Prices come from the ledger and the NPC's `price` facts.
- The NPC reactions turn on with `NPC_REACTIONS` only.
- The canon seed reads the places and the NPCs of the pack. The pack file `world_agents.json` is deleted.
- The canon review still reads the stored `world_fact` rows of old sessions. A seed patch for such a fact names the place file or the NPC file.
- Old saves can be reset.

## Why

- Fredrik, 2026-12-14: no feature flags, and no parallel old and new paths. Tests are the safety net.
- Prices come from the ledger and the NPC's `price` facts ([0025](0025-facts-first-prose-after.md), [0028](0028-live-goods-on-the-ledger.md)). The server price step of the prototype had no use.
- If world agents come back, they come back as ledger facts, not as this prototype.
- One path is easier to read, to test and to change.
