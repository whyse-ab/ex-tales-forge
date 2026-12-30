# Design: locations in game state

Status: design, no code. Decisions by Fredrik, 2026-10-21. Follows up
[social layer §11](design-social-layer.md#11-next-design-topic-location-in-game-state).
Context: [Tin Valley world](design-tin-valley-world.md),
[Tin Valley adventure](worlds/tin-valley/adventure.md), [principles](principles.md).

## 1. Problem

Movement bugs (walk to the inn and end up at the smithy; flee and nothing moves)
come from the story and the system disagreeing on where a character is. The fix:
the game tracks location, and the GM narrates from it. The GM never decides
where someone is.

## 2. One fixed grid at every scale

From the original game: every map is a fixed **20×20 grid**, at every scale.

- Each cell holds one **item** from that scale's legend.
- A cell may open into its own 20×20 **child grid**.
- Shapes are made from items. A circular tower is wall items placed in a circle.
- Fixed size makes maps and room drawings easy to render and to reason about.

Example legends (world-pack data, not code):

| Scale | Items |
|---|---|
| region | forest, river, mountain, road, hills |
| settlement | street, square, building |
| building / room | wall, door, bar desk, table, chair |

```mermaid
flowchart TD
  R["Region grid 20×20<br/>~500 m/cell<br/>Tin Valley"] -->|cell opens| S["Settlement grid 20×20<br/>~10 m/cell<br/>Tin Valley village"]
  R -->|cell opens| M["Mine workings 20×20"]
  S -->|footprint opens| B["Building grid 20×20<br/>1 m/cell<br/>Valley Inn, smithy"]
  B -->|door / stairs| C["Room grid 20×20<br/>1 m/cell<br/>common room"]
```

## 3. Structs (sketch)

Pure core, plain structs, match on `%Struct{}`, no function with 4+ params.

```elixir
%Grid{id: :valley_inn, scale: :building, cell_m: 1,
      cells: %{{x, y, z} => %Cell{item: :table, child: nil}}}

%Cell{item: atom(), child: grid_id | nil}

# Path from the top grid down to one cell.
%Position{path: [{:tin_valley_region, {3, 7, 0}},
                 {:tin_valley_village, {2, 3, 0}},
                 {:valley_inn, {10, 4, 0}}]}
```

Legends (which items exist at which scale, what blocks movement, what is a link)
live in the world pack.

### Levels (z)

Cells are keyed `{x, y, z}`. `z = 0` is ground, `1` a second floor, `-1` a
cellar or underground caverns. Stairs, ladders and shafts are link items between
`z` and `z ± 1`.

### Tiles, not borders

20×20 is the viewing window and the storage tile, not a world boundary. Tiles
join at their edges: scrolling past an edge loads the neighbouring tile (the
child grid of the neighbouring parent square), and the parent square stays
visible around the view. The world scrolls without end.

Neighbour lookup (idea): stepping east off the tile under parent cell
`{px, py, z}` lands in the child grid of parent cell `{px + 1, py, z}`, at
`{0, y}`. Same for the other three edges.

### Large features

- A great river is a chain of river cells across tile edges; a river trip
  follows the chain.
- Large underground structures are many joined tiles at `z = -1`.
- Long trips travel at parent scale (~500 m/cell) and drop to detailed tiles
  only where something happens.

## 4. Multi-cell buildings

A building may cover several cells of its parent grid. One rule: a **footprint**
is the set of cells that share one `child`. All of them open into the same grid.

## 5. Movement and distance

- Movement = neighbour steps inside a grid, plus crossing **links**.
- Doors and stairs are items that link two grids (cell to cell).
- Distance is derived from two positions (cells × `cell_m`, plus link hops).
  This feeds [Hearing](design-social-layer.md) distances later.

## 6. Scales (proposed)

| Level | Cell size |
|---|---|
| region | ~500 m |
| settlement | ~10 m |
| building / room | 1 m |

All cell sizes are **proposed** and tuned in playtest.

## 7. Build order

Bottom-up from Tin Valley: region > village > Valley Inn and smithy > common
room, plus the mine workings. Upgrade the existing files in
`priv/adventures/tin_valley/world/*.md` (they already carry `scale`, `parent`,
`at: [x, y]`, `fixtures`, `aliases`) with grids, rather than inventing a new
format. `fixtures` become cell items; `at` becomes the cell in the parent grid.

## 8. Later: generated continents

Thobias's continent generator (`fpahlen/tales-forge-new-31993d9d`,
`world-generator/`, TypeScript, seed-deterministic, 384×256 cells, JSON export
with biomes, kingdoms, settlements) can feed the top levels by sampling biomes
into region cells. Not now.

## 9. Open questions

- Cell sizes per scale (see §6).
- How the GM gets the position (and nearby items) into its prompt.
- How Jev resolves "go to the inn" into a target path.

## Review notes

- The mapping in §7 (`fixtures` become cell items, `at` becomes the cell in the
  parent grid) is a proposal, pending Fredrik's check.

## 10. Step 1: grid files (built)

- Each grid is an ASCII block, one character per cell, 20 rows of 20:
  `priv/adventures/<pack>/world/grids/<scale>/<location>_z<z>.txt`. Row 0 is north.
- The grid directory names its scale; one legend per scale: `world/legends/<scale>.json` with `scale`, `cell_m`
  and `items` (`char => {item, blocks, opaque, link}`). `blocks` stops
  walking, `opaque` stops sight (a window blocks walking, not sight); both
  default false. `link: {dz: ±1}` marks stairs.
- `TalesForge.World.Locations.Pack.grids/1` loads them by location id.
- `TalesForge.World.Locations.Legend`, `Grid` and `Cell` parse them (pure).
- Always on (its flag was retired on 3 Dec 2026): when the place
  (`location_id`) has a grid, the GM prompt gets "Around the character (from
  the map)" from `TalesForge.World.Locations.Prompt`. Step 1 keeps no position in
  the game state: the character stands on the main door facing in, until a
  later step maps the player's words to `Move.approach/3` and stores it.

## Start positions (#1366)

- A character file can set an optional `start` to a fixture name or alias, such as `"bar"`, or to a walkable cell `[x, y]` or `[x, y, z]`. The start applies to the NPC's `default_location_id` or to the player's starting place.
- The game places a character next to a named fixture, facing away from it into the place.
- A place's `keeper` starts next to its bar when the keeper has no authored start.
- Every other character, and every character whose start cannot be used, starts at `Entrance.start/3`. Stored positions on the same grid stay as they are.

## Future: pictures and a map view

1. Location pictures are made while authoring the adventure, not during play: generated from the grid and the world's style guide, checked by the author against the grid so nothing invented slips in, then stored with the adventure and shown to every player.
2. A 20×20 tile view where you click to move, using the movement code, once the character's position is stored.

## Next: what a character sees

Each legend item has a height and a noticeability. Each character has an eye height (from race and size, changed by stance) and a perception threshold (from skill and situation). An item hides what's behind it only if it's taller than the viewer's eyes, and an item is listed for the GM only if it's in view and passes the threshold. Two characters on the same square can see different things.

The GM never gets the grid or the map, only this computed list.

## Ground map and overlays

A location is a ground map plus a stack of sparse overlays. Each overlay holds only the cells it changes and has a height in metres (z), and a cell reads as the topmost overlay that has something there. Events add, swap or remove overlays (a bridge destroyed becomes a ruined-bridge overlay, a flood adds a swamp overlay), so the ground map never changes. Overlays can also move over time: a spreading flood, a storm, or an army of orcs on the march. A building is a few overlays at different heights. Stairs, ladders and wells are links between overlays, so jumping into the well drops you 10 m to the overlay below. An overlay belongs to one grid at one scale, and an event covering many grids writes one overlay per grid.
