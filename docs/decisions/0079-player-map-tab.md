# 0079, The player Map tab shows the current place's 20×20 grid

- **Date:** 2026-12-19
- **Decision:**
  - The Map is a tab in the existing play sheet, beside Scene, Character and Bookmarks. It is not a separate minimap (Fredrik, 2026-12-19).
  - v1 is read-only and has no fog-of-war. Both come later as separate PRs.
  - Grid reading stays in `TalesForge.World.Locations` (`MapView`, through `TalesForge.World.map_view/2`). The web component only draws the read model it gets.
  - Strangers stay unnamed on the map. A known character shows an initial. The map shows only the grid and the characters that the player character sees, so it never shows hidden containers, hidden items or secrets.
  - The play page reads the session again after each chronicle command, so a walk on the grid moves the marker too.
  - No feature flag: the tab ships directly.
- **Why:** The player sees where the player character stands and which way it faces, with one grid reader for the prompt and the page.
- **Alternatives rejected:**
  - A pinned minimap outside the tab.
  - A second grid parser or legend lookup in the web layer.
  - Fog-of-war and tap-to-move in the first PR.
- **Link to issue/PR:** #1066
