# 0098, Remove the Orc nest branch from Tin Valley

- **Date:** 2026-12-22, issue 1152
- **Status:** accepted (2026-12-22)
- **Decision:**
  - We remove the places `orc_nest` (Orc nest) and `orc_approach` (Cut above the nest) and the `orc_nest` front from Tin Valley.
  - We remove all links to them: the Market Square exit, the region legend and grid cell, the adventure route line and the Tinjacks `player_out_of_reach` list.
  - Prose where characters blame orcs stays. It is rumor, not a place.
- **Why:** The Orc nest is not part of the Tin Valley story. Each place in the adventure must serve the story. Now `mix world.plot_depth` shows only the active places: 10 places, 0 unreachable.
- **Alternatives rejected:** Keep the places but hide them (prod shows all content). Replace them with a new place (out of scope for this issue).
- **Link to issue/PR:** https://github.com/whyse-ab/ex-tales-forge/issues/1152
