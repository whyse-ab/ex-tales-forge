# 0089, Character Appearance describes only the character, clothing and personal items

- **Date:** 2026-12-20, Fredrik, issue 1117
- **Status:** accepted (Fredrik 2026-12-20)
- **Decision:**
  - Every character `## Appearance` field describes only the character, their clothing, and their personal carried items. It omits furniture, counters, walls, and where the character stands.
  - A character's standing spot and surrounding furniture belong in the place description or scene description.
- **Why:** `TalesForge.Characters.VisualPrompt` reads `Appearance` directly to build turnaround sheets (decision 0088). Room furniture in `Appearance` makes the image model draw bars, tables, and scenery props on a plain character turnaround sheet.
- **Alternatives rejected:**
  - Stripping place words from `Appearance` with heuristics in the prompt builder.
  - Keeping a second appearance field only for images.
- **Link to issue/PR:** #1117
