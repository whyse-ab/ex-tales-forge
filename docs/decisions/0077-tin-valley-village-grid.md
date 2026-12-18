# 0077, Tin Valley village 20×20 grid and parent-first exits

- **Date:** 2026-12-18
- **Decision:**
  - Leaving a place (`/go out`, `/go outside`, `/go leave`) goes to its `parent` before any hand-written exit; `door` still wins when a place names one.
  - The `valley_inn` ↔ `market_square` shortcut exits are removed; the place tree is the route.
  - A child place's cell on its parent's grid is a walkable door, and a character leaving the child stands on that cell, facing the first walkable neighbour (south, east, west, north).
  - `/go` is the one movement command: a named place changes place, while a compass direction or a spot walks on the grid of the current place. Grid walks update the stored position only, book no `move` fact, and cost no tick.
  - Ending a walk on a child door stays in the parent, standing at the door; entering the child is by naming the child (`/go <child>`).
  - Child cells come from the place tree (`parent` + `at`), not from a `child` key in the legend.
  - The grid folder name is the legend scale (`settlement`), independent of any other scale name.
- **Why:** Stepping outside the Valley Inn puts the player on the Tin Valley village street under the same grid rules as inside, with one source of truth for child doors and one movement command.
- **Alternatives rejected:**
  - Keeping shortcut exits between `valley_inn` and `market_square` beside the place tree.
  - Storing child ids in the legend's `Cell.child` field instead of reading them from the place tree.
  - Auto-entering a child place when a walk ends on its door cell.
- **Link to issue/PR:** #1059
