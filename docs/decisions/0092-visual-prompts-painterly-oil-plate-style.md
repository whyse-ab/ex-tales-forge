# 0092, Visual prompts lock in light painterly oil-plate realism and tightened wardrobe guard

- **Date:** 2026-12-21, Fredrik, issue 1121
- **Status:** accepted (Fredrik 2026-12-21)
- **Decision:**
  - `TalesForge.Characters.VisualPrompt` updates the shared style line for both `turnaround/1` and `scene/1` to `"Grounded adult heroic fantasy, realistic oil-and-ink book-plate illustration with subtle matte brushwork and natural chiaroscuro, not cartoonish, not a modern photograph."`
  - This supersedes the photorealistic style line from [0090](0090-visual-prompts-enforce-medieval-fantasy-era.md).
  - Both `turnaround/1` and `scene/1` tighten the pre-industrial medieval-fantasy wardrobe guard to specify flat-soled turned-leather boots and collarless laced or belted wool cloaks, surcoats, and tunics, and to exclude chunky treaded combat soles, notched lapels, modern collars, zippers, and modern factory-made boots.
- **Why:** On 2026-12-21, after a live A/B test on Elin Harrow and review by Slick (Creative Director), Fredrik locked in light painterly oil-plate realism over live-action photorealism so character sheets and scenes match the Living Manuscript parchment UI. The tighter wardrobe guard removes modern boot soles and lapels that still appeared under decision 0090.
- **Alternatives rejected:**
  - Keeping live-action photorealism from decision 0090.
  - Editing individual character `Appearance` files in `priv/adventures/tin_valley/npcs/` to carry style or boot and collar rules.
- **Link to issue/PR:** #1121
