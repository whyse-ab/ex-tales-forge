# 0090, Visual prompts enforce pre-industrial medieval-fantasy clothing and props

- **Date:** 2026-12-20, Fredrik, issue 1119
- **Status:** accepted (Fredrik 2026-12-20); style line and wardrobe guard superseded by [0092](0092-visual-prompts-painterly-oil-plate-style.md)
- **Decision:**
  - `TalesForge.Characters.VisualPrompt` holds one shared style line and era guard for all visual prompts.
  - `turnaround/1` adds a pre-industrial medieval-fantasy attire clause: hand-stitched linen, roughspun wool, leather, tunics, cloaks, lacing, ties, and forged buckles; no modern clothing, tailored lapels, modern shirt collars, zippers, or factory-made boots.
  - `scene/1` adds the era guard to every `mix visuals.scene` prompt: medieval-fantasy setting and attire, light only from candlelight, hearth firelight, or iron lanterns, and no modern clothing, lapels, electric or shaded lamps, or modern props. `--dry-run` prints the exact prompt.
  - The style line "Grounded adult heroic fantasy, realistic." stays the same.
- **Why:** The image model drew modern suits, collars, and shaded lamps. One central guard keeps every image in the era, without edits to each character file.
- **Alternatives rejected:**
  - Adding era words to each character `Appearance` field.
  - Changing the overall style line.
- **Link to issue/PR:** #1119
