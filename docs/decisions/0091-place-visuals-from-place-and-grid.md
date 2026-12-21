# 0091, Place visuals come from the place description and its grid

- **Date:** 2026-12-21, Fredrik, issue 1122
- **Status:** accepted (Fredrik 2026-12-21, Option A)
- **Decision:**
  - `TalesForge.World.VisualPrompt.place/2` builds the establishing prompt of a place in pure Elixir. It uses the place markdown (`name`, `scale`, `appearance`, `appearances`, `fixtures`, prose) and, when present, the grid.
  - The grid gives the real size (`cell_m` × width and height, in m or km) and a short layout: each notable item with its compass area. Repeated items get one summary line.
  - A `building` or `room` gets an eye-level first-person view, looking in from the main door when the grid has one. A `settlement` or `region` gets an elevated panoramic view.
  - The prompt ends with the shared style line and era guard of `TalesForge.Characters.VisualPrompt.style/0` and `scene_era/0`, and "No people, no text, labels, map borders, or UI." So the image is a clean backdrop.
  - `mix visuals.place <adventure> <place_id> [--out PATH] [--z LEVEL]` writes the image. New names use `place` (docs/vocabulary.md).
- **Why:** The place data and grid already hold the look and the layout. One pure builder keeps place images in the locked-in style, with no second copy of the style text.
- **Alternatives rejected:**
  - Option B: render the ASCII grid as a PNG floorplan for `--ref` edits.
- **Link to issue/PR:** #1122
