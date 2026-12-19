# 0078, Tin Valley region 20×20 grid and deterministic terrain events

- **Date:** 2026-12-19
- **Decision:**
  - `tin_valley_region` uses a 20×20 region grid (`scale: region`, `cell_m: 200`) with five terrain types (`valley road`, `tin hills`, `pine woods`, `creek`, `scree`) and walkable door cells for every region child.
  - Region child coordinates shift into `0..19` while keeping their relative offsets: `tin_valley_village` at `[5, 10]`, `mine_workings` at `[10, 13]`, `orc_approach` at `[15, 12]`, and `west_road` at `[1, 10]`.
  - Compass walks on a region grid move one cell per `/go <direction>` command and advance the world clock from `cell_m`.
  - `/look` on a region grid names the terrain underfoot and nearby places by direction and distance, never as raw ASCII.
  - `TalesForge.World.Locations.TerrainEvents` rolls deterministic grounded events (`cart_tracks`, `weather_shift`, `ore_outcrop`, `distant_smoke`, `muddy_ford`) from terrain, cell, game seed, and time of day. Most steps stay quiet.
  - Each rolled event books one `terrain_event` chronicle fact at `[x, y]`. A later visit to that cell reads the booked fact back and does not roll again. The GM receives terrain, surroundings, time of day, and any booked event, and writes prose only.
  - Way-out phrases ("step outside", "go outside", "leave", "leave the inn", "leave the village") resolve to the parent place via `Movement.way_out/2` and drop clarification when a parent exists.
  - The admin turn view formats coin moves with `TalesForge.World.money/1` so 30 copper shows as "3 silver".
- **Why:** Walking out of Tin Valley village works with the same grid commands as the village street, adds grounded wilderness texture without LLM structured output or invented entities, and removes clarification friction on plain way-out phrases.
- **Alternatives rejected:**
  - Letting the GM create new persistent places, strangers, or items on the region grid.
  - Adding a separate journey LLM lens or visual map UI.
  - Adding a new coin formatter instead of reusing `TalesForge.World.money/1`.
- **Link to issue/PR:** #1062, #1061
