# 0094, Add illustrated chapter plates to the Tin Valley prologue

- **Date:** 2026-12-21, Fredrik and Slick, issue 1133
- **Status:** accepted (Fredrik and Slick 2026-12-21)
- **Decision:**
  - The Tin Valley prologue shows three illustrated 16:9 chapter plates in a Pitch -> Road -> Threshold arc:
    - Beats 1–5: `drovers_rest` (The Pitch at the Drover's Rest)
    - Beats 6–8: `the_narrows` (The Road through the Narrows)
    - Beats 9–10: `valley_inn_doorway` (The Threshold at the Valley Inn doorway), handing directly into `valley_inn.webp` on Turn 1.
  - Prologue beat-to-plate mapping lives in the optional `plates` frontmatter field of `priv/adventures/<id>/prologue.md`, so `TalesForgeWeb.CreationPrologue` stays adventure-agnostic and renders the plate slot only when resolved plates exist.
  - Prologue plates live as static WebP files under `priv/static/images/prologue/<adventure>/<slug>.<ext>` and resolve through `TalesForge.Visuals.prologue_plate_url/3`, following decision 0093. Missing files are dropped so broken images are omitted.
- **Why:** Three chapter plates give the ten-beat prologue visual rhythm while keeping download size small (~352 KB total) and framing the arrival at the Valley Inn on Turn 1. Frontmatter-driven mapping keeps adventure content out of UI code, and static path resolution matches place shots and character portraits.
- **Alternatives rejected:**
  - Hardcoding Tin Valley plate URLs or beat indices inside `CreationPrologue`.
  - Generating a separate image for every beat, which would inflate page weight and fragment the narrative arc.
- **Link to issue/PR:** #1133
