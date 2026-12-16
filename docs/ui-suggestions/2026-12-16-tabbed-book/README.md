# Play screen: one tabbed book page (2026-12-16)

Concept mockups for discussion. Fredrik asked for these after looking at the current play screen and recalling the agreed "book with tabs" look: Direction C, the Living Manuscript ([player UI directions](../2026-10-16-player-ui-directions/README.md), [build spec, PR #688](../2026-12-02-direction-c-build/README.md)).

The current right column is a stack of separate cards: Visuals (scene and Present list), skills, and Bookmarks. The proposal makes the play screen one open book. The left page is the story. The right page is a single page with leather bookmark tabs on its right edge, Scene, Character and Bookmarks, and it stays fixed beside the story. On a phone the same three tabs become a bottom sheet.

![Now and the tabbed book](preview.png)

| Mock | File |
| --- | --- |
| Now / tabbed book, side by side | [preview.png](preview.png) |
| Desktop 1440×900, Scene tab open | [mock.png](mock.png) |
| Desktop 1440×900, Character tab open | [mock-character-tab.png](mock-character-tab.png) |
| Phone 390×844, bottom sheet open on Scene | [phone.png](phone.png) |

![Scene tab](mock.png)

![Character tab](mock-character-tab.png)

![Phone](phone.png)

## Tab style

The tabs follow the expanded Direction C pages with bookmark tabs (c3 bookmarks, c4 memories, c5 character, c6 portraits). Those source files are not in this repo. The build spec folder keeps small copies of [c5](../2026-12-02-direction-c-build/c5-character-light.jpg) and [c6](../2026-12-02-direction-c-build/c6-portraits-light.jpg).

- Shape: leather tabs with rounded outer corners and a dashed stitch line, labels set vertically in Cormorant SC. The open tab is pulled out wider; the others are slightly duller.
- Colours: Scene red `#8e2a22`, Character green `#3f5f3a`, Bookmarks blue `#34466e`.
- A silk ribbon with a notched end hangs from the top of the right page, in the colour of the open tab.
- Palette and fonts are the Direction C tokens from the build spec: vellum `#efe4c9`, ink `#2a2016`, rubric `#9b2d20`, gold `#d4b06a`, player line `#7a2318`; EB Garamond, Cormorant SC, Cinzel Decorative.

## Differences from the original C mocks

1. **Layout.** In the expanded mocks the story is a single page with side panels outside the book. Here the play screen itself is one open book: story on the left, one tabbed page on the right. A dark leather cover shows around the pages.
2. **Tab labels.** The originals have Story, Memories, Character and Portraits. These use Scene, Character and Bookmarks. There is no Memories tab, because the build spec lists Memories as later work.
3. **Room and header.** The mocks keep the current dark navy room and the current header, so the before and after compare fairly. The C mocks use a light stone room or a candlelit one, with world-status chips.
4. **Scene page.** The scene name is a C-style title under the small red label "The scene", not the plate in the current build. The people present are plain rows with rules between them, not boxed cards.
5. **Content fixes shown.** No grey narrator box and no "engine refuses" line. The GM reply is plain prose with a drop cap. The two guild men have descriptive labels, and the moods vary. The Brenna paragraph ends earlier, at "…walked in from the road."
6. **Character page.** It shows only the four skills from the current screen, so it looks sparse next to the full C character spread.
7. **Phone.** The build spec puts the phone tabs at the bottom of the sheet, so the three leather tabs sit there rather than on the side. The sheet is shown open.

The mocks are static PNGs rendered from HTML in headless Chrome. No AI image generation was used.
