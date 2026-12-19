# 0080, The Map tab uses lettered entrances, numbered characters and named tones

- **Date:** 2026-12-19
- **Decision:**
  - Entrances are letters (`A`, `B`, `C` ...) in `{y, x}` order, then by name. An entrance is a place on its door cell, or a cell whose legend item is a proper name (it starts with an uppercase letter).
  - Each entrance shows once in the legend, as its letter. The terrain legend leaves out kinds that show only on entrance cells.
  - Other characters in sight are numbers (`1`, `2`, `3` ...) in `{y, x}` order, then by id. Numbers are per map view, not stable ids across turns.
  - A character that the player character does not know shows as `Stranger`, never by name (decision 0068).
  - The 'You' marker is a crimson (`#8b1e1e`) arrow with a light halo. On an entrance, the letter stays visible in the cell corner.
  - Tones are named by terrain meaning (timber, ochre, road, sage, olive, stone, slate, ember, walnut), not by legend index. A kind with no tone takes the neutral paper tone.
  - Distances are whole metres below 10 m and the nearest 5 m from 10 m up, stored as integers.
- **Why:** The player sees at a glance where the player character is, which places it can enter, and who is near. A new kind cannot silently take the wrong colour. Plain numbers read better in prose.
- **Alternatives rejected:**
  - Tones by legend index.
  - Initials for known characters.
  - Half-metre distances.
- **Link to issue/PR:** #1068
