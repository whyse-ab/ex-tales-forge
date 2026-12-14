# Direction C (Living Manuscript) build spec

**History.** The `UI_MANUSCRIPT` flag was retired on 3 Dec 2026 on Fredrik's word (hobby mode: show all changes on prod). The skin is on for everyone, and creation ships without a flag. The flag text below is kept as the record of how the slices were planned.

2026-12-02. Docs only. Turns the 16 Oct concept ([player UI directions](../2026-10-16-player-ui-directions/README.md)) into slices Case can give Bobby.

Fredrik asked for the player play UI to follow Direction C. Hobby mode, prod only; he merges. Merged game PRs auto-ship after the smoke check, so every slice had to be safe alone, behind the flag `ui_manuscript` (env `UI_MANUSCRIPT`, default off, same pattern as other `TalesForge.Ops.Config` flags; retired 3 Dec 2026). That was a play-page flag, not a world feature on the session.

The play page today (`PlayLive`, `PlayComponents`): a story log of scene rows plus `turns.player_action` / `turns.narrative` (and a thought entry when `CHARACTER_MEMORY=on`), an action form with an Act button, a Visuals panel (location, `scenes.image_url`, people present), and a Character & gear panel below. On viewports below `lg`, the story column is `calc(100dvh - 5.5rem)` with the input at its bottom; Visuals and Character & gear follow after a scroll.

![Gameplay, light](c2-light.jpg)

## Tokens (from the mockup CSS, do not invent)

The book page is the same in light and dark; only the room around it changes.

- Fonts: EB Garamond (body), Cormorant SC (small caps, “you said”, labels), Cinzel Decorative (drop caps), Inter (chrome).
- Page: vellum `#efe4c9`, ink `#2a2016`, rubric and drop cap `#9b2d20`, gold `#d4b06a`, player line `#7a2318`, “you said” `#9b6a50`, placeholder `#8f887a`, folio muted `#8a7458`.
- Parchment: `radial-gradient(ellipse at 50% 45%, #f4ead2 35%, #d9c6a0 100%)`. A CSS gradient only; do not ship the mockup’s noise texture or other heavy images.
- Write button: background `#d4b06a`, text `#1a1408` (in light mode the text is `#fff8e8`).
- Room, dark: `radial-gradient(ellipse at 50% 0%, #2a3442 0, #141920 60%, #0c0f14 100%)`, room text `#e9e1cf`, muted `#8892a0`.
- Room, light: `radial-gradient(ellipse at 50% 0%, #f4f0e8 0, #e6e0d4 55%, #d3ccbe 100%)`, room text `#2a2620`, gold darkened to `#8a6216`.

Today’s play CSS already uses `--paper-*` in light and dark. Under the flag, remap those to the tokens above.

## 1. Slices (smallest first, each display-only, each behind the flag)

1. **Tokens and page frame.** Restyle only. Fonts, parchment palette, ink colours, the page frame. No new data. Size: small. Check: with the flag on, the play page uses the tokens above in light and dark; with it off, today’s look is unchanged.

2. **Story column as manuscript prose.** Restyle of existing turns and scenes. Each GM turn (`turns.narrative`) opens with a drop cap, at most 3 lines tall. Player lines (`turns.player_action`) are italic, ink `#7a2318`, marked “you said”. A new scene (`scenes.narrative`) is a fleuron break, not a second chat heading. Size: small. Check: a session with several turns and a scene change reads as one book; drop caps and contrast hold at 390 px.

3. **Input as a quill line.** Restyle only of the existing action form. Keep A’s fixed bottom bar (already at the bottom of the story column). Placeholder in the manner of “Speak as [name], or describe what you do…”, using `world_state["character"]["name"]`. The Act button can read Write. Size: small. Check: the bar stays visible at 390 px, including the safe area; submit still sends `message`.

4. **Character sheet panel.** Restyle of existing `world_state["character"]`. Show what the panel already shows: `name`, `race`, `wounds`, `wound_max`, `vitality`, `coins`, `skills` (effective % from `skill_rows/1`), `inventory` (`name`, `quantity`). Also show data already on the character but not on the panel: `stats` (`STR`, `DEX`, `CON`, `INT`, `WIS`, `CHA`) and a quiet “lesson pending” mark from `learning_failures` when a skill’s count is above 0. Size: small. Check: the same numbers as today, in the manuscript frame; on a phone this is the Character tab of the bottom sheet.

   ![Character sheet, light](c5-character-light.jpg)

5. **Portraits, static first.** Restyle of people already in Visuals (`present_npcs`: `id`, `name`, `role`, `portrait_url`, `wounds_label`). Use an initials monogram seal (the play page already has `npc_initials/1`) when `portrait_url` is empty. Use a real portrait only when `portrait_url` is a non-empty URL. In the pack and world defaults today, `portrait_url` is `nil`; no image generator exists in `lib/`. Size: small. Check: every present person has a seal or, only if a URL exists, that image.

   ![Portraits, light](c6-portraits-light.jpg)

6. **Bookmarks.** The player marks a passage in the story. No bookmark store, schema or UI exists. Needs a small new store (a row pointing at a turn or scene in the session, plus an optional short note) and a Bookmarks tab. Size: medium. Check: a bookmark survives a reload and opens the marked passage; with the flag off, nothing is written.

7. **Memories.** Later. There is no player-facing journal, and no GM summary for the player (`history_strip` is prompt injection; `Playtest.Summary` is admin-only). The closest engine data is `character_memories` (`kind`, `text`, `felt`, `salience`, `secret`, `tick`, `tier`, `about`, `weight`, `belief`), written when `CHARACTER_MEMORY` is `on` or `shadow`. That flag defaults to `off`, stays off in prod until Fredrik says otherwise (`docs/hobby-mode.md`), feeds the GM prompt, and is not shown on the play page. Player thoughts (`turns.thought`) appear in the story only when `CHARACTER_MEMORY=on`; they are not a Memories panel. Do not invent cards from those sources in this slice.

8. **Illustrations.** Later. `scenes.image_url` is filled from the location’s `scene_image_url`; every location in the seed has `nil`, and Visuals already falls back to the location name. There is no image-generation path in `lib/`. New generated plates would spend against the decided hobby ceiling `AI_CAP_DAY_USD=5` on prod (`docs/hobby-mode.md`; setting the secret still needs Fredrik’s go). Static fallback: a few hand-picked scene plates per location in the pack, or none.

## 2. Phone layout rules (kept from A)

- One column. The story fills the screen. No horizontal scroll at 390 px.
- Input is fixed at the bottom and respects `env(safe-area-inset-bottom)` (not in the CSS today).
- Side panels become one bottom sheet with steady tabs in a fixed order: Character, then Memories, then Bookmarks. Tabs never move or hide when a later slice is still empty; an empty tab says so.
- Body text at least 17 px, tap targets at least 44 px, text contrast at least 4.5:1, drop caps no taller than 3 lines.
- Laptop: story column at most ~70 ch, panels pinned at the side. (Today Character & gear sits under the story even on a wide screen.)

## 3. Data table

| Slice | Kind | Data |
| --- | --- | --- |
| 1 Tokens and frame | Restyle | None |
| 2 Story column | Restyle | `turns.narrative`, `turns.player_action`, `scenes.narrative`; optional restyle of `RollLine` from `turns.mechanical_resolution` |
| 3 Quill input | Restyle | Action form; placeholder uses `character.name` |
| 4 Character sheet | Restyle | `character` fields listed in slice 4 |
| 5 Portraits | Restyle | `present_npcs` / `portrait_url`; initials if empty |
| 6 Bookmarks | New data | New store |
| 7 Memories | New data / later | No player-visible source today |
| 8 Illustrations | Later | `scenes.image_url` is empty in the seed; no generator |

## 4. Out of scope and open questions

Out of scope for this plan: C1 prologue creation, the “Build by the numbers” door, suggested-action chips, the world status strip, NPC mood lines, and “How X sees you”. `mood` and `relationships` exist on the character schema but are not shown on the play page.

Open questions:

- Dice: the mockup hides the roll behind a ✶ mark. Today `RollLine.text/1` always sits under the GM entry, and there is no hide-dice player setting. Decide in slice 2 whether the flag shows ✶ instead, with the numbers still available from `mechanical_resolution`.
- Should Memories later show non-secret `character_memories` (character memory has been on for everyone since 3 Dec 2026), or does it need its own player-facing store?
- ~~Who may turn `UI_MANUSCRIPT` on in prod~~ History: answered. Fredrik retired the flag on 3 Dec 2026 and the skin is on for everyone.
